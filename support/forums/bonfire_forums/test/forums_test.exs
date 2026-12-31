defmodule Bonfire.ForumsTest do
  use ExUnit.Case, async: true
  alias Bonfire.Forums
  alias Bonfire.Forums.Catalog

  test "only known sort names reach the feed" do
    for value <- [nil, "downvote", %{}, "top"], do: assert(Forums.sort(value) == "hot")
    for value <- ~w(active new hot), do: assert(Forums.sort(value) == value)
  end

  test "hot uses a rolling week, new uses creation, active bumps one thread per reply" do
    assert %{sort_by: :popularity_score, time_limit: 7} = Forums.filters("hot")
    assert %{sort_by: :date_created} = Forums.filters("new")
    assert %{sort_by: nil, dedup_by_thread: true} = Forums.filters("active")

    for order <- ~w(hot new active) do
      exclusions = Forums.filters(order).exclude_activity_types
      assert :vote in exclusions and :like in exclusions
      refute :boost in exclusions
      assert :reply in exclusions == (order != "active")
    end
  end

  test "catalog preserves search and opaque cursor across pages" do
    assert Catalog.params("", nil) == [limit: 20, nsfw: "exclude", sort: "active"]
    query = Catalog.params("臺灣 & Linux", "a+/=")
    assert query[:sort] == "relevance"
    assert query[:q] == "臺灣 & Linux"
    assert query[:cursor] == "a+/="
  end

  @item %{
    "handle" => "!birds@host.example",
    "instance" => "host.example",
    "actor_uri" => "https://host.example/c/birds",
    "nsfw" => false
  }
  test "catalog entries are independent of server software" do
    for platform <- ~w(lemmy piefed nodebb mbin catodon) do
      item = Map.put(@item, "software", platform)

      assert {:ok, [%{software: ^platform, title: "!birds@host.example"}], "next"} =
               Catalog.parse(%{"items" => [item], "next_cursor" => "next"})
    end
  end

  test "malformed, sensitive and mismatched actors are skipped" do
    bad =
      for url <- [
            "http://host.example",
            "https://other.example/",
            "https://a@host.example",
            "https://127.0.0.1",
            nil
          ],
          do: Map.put(@item, "actor_uri", url)

    items = [nil, %{}, Map.put(@item, "nsfw", true), @item | bad]

    assert {:ok, [%{handle: "!birds@host.example"}], nil} =
             Catalog.parse(%{"items" => items, "next_cursor" => %{}})

    assert {:error, :invalid_page} = Catalog.parse(%{"items" => nil})
  end

  test "a catalog page is bounded" do
    assert {:ok, entries, nil} = Catalog.parse(%{"items" => List.duplicate(@item, 100)})
    assert length(entries) == 20
  end

  test "a forged actor outside the current results does not start a lookup" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        flash: %{},
        current_user: %Bonfire.Data.Identity.User{id: "01MB2D8CT8N063SF630TKA6N6Q"},
        signed_in: true,
        remote: [%{uri: @item["actor_uri"]}],
        busy: false
      }
    }

    assert {:noreply, result} =
             Bonfire.Forums.Web.ForumsLive.handle_event(
               "resolve",
               %{"uri" => "https://other.example/forged"},
               socket
             )

    refute result.assigns.busy
    refute result.redirected
  end

  test "explore page renders untrusted text escaped" do
    assigns = %{
      __changed__: nil,
      __context__: %{},
      live_action: :explore,
      signed_in: true,
      page_title: "Forums",
      term: "test",
      groups: [%{id: "id", profile: %{name: "Local"}}],
      cursor: nil,
      busy: false,
      problem: nil,
      remote: [
        %{
          title: "<script>",
          handle: "!a",
          software: "lemmy",
          subscribers: 55,
          uri: "https://example.org"
        }
      ],
      next: "c"
    }

    html =
      Bonfire.Forums.Web.ForumsLive.render(assigns)
      |> Phoenix.HTML.Safe.to_iodata()
      |> IO.iodata_to_binary()

    assert html =~ "Local"
    assert html =~ "&lt;script&gt;"
    assert html =~ "phx-value-uri"
  end
end

defmodule Bonfire.Forums.ReadingTest do
  use ExUnit.Case, async: true
  alias Bonfire.Forums.Reading

  test "literal query and scopes survive pagination" do
    url = Reading.url("/forums", "active", "a&b %_", true, true, "abc")

    assert URI.decode_query(URI.parse(url).query) ==
             %{
               "sort" => "active",
               "q" => "a&b %_",
               "unread" => "1",
               "joined" => "1",
               "before" => "abc"
             }

    assert Reading.term(["malformed"]) == ""
    assert String.length(Reading.term(String.duplicate("台", 150))) == 120
    assert Reading.page(nil, nil, "keyword", true, nil) == {[], nil}
  end

  test "content warnings precede body text" do
    assert Reading.label(%{summary: "CW", name: "hidden", excerpt: "hidden"}) == "CW"
    assert Reading.label(%{summary: nil, name: "", excerpt: "<p>abc</p>"}) == "abc"
  end

  test "guest cannot mark an arbitrary activity read" do
    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, flash: %{}, signed_in: false, unread: true}
    }

    assert {:noreply, result} =
             Bonfire.Forums.Web.ForumsLive.handle_event(
               "mark-forum-read",
               %{"row" => "page"},
               socket
             )

    assert result.redirected || result.assigns.flash != %{}
  end
end

defmodule Bonfire.Forums.LibraryTest do
  use ExUnit.Case, async: true
  alias Bonfire.Forums.{Library, Reading}

  test "only authenticated readers can request their private views" do
    for view <- ~w(saved following) do
      assert Library.view(view, true) == view
      assert Library.view(view, false) == "feed"
    end

    assert Library.view("list", false) == "list"
    assert Library.view("unknown", true) == "feed"
    assert Library.change(nil, [], "row", "watch") == :unavailable
    assert Library.change(%{id: "user"}, [], "not-present", "save") == :unavailable
  end

  test "private list pagination preserves search, unread and membership" do
    url = Reading.url("/forums", "new", "a&b", true, true, "abc", "following")

    assert URI.decode_query(URI.parse(url).query) == %{
             "sort" => "new",
             "q" => "a&b",
             "unread" => "1",
             "joined" => "1",
             "before" => "abc",
             "view" => "following"
           }
  end

  test "only link to HTTPS origins without embedded credentials" do
    assert Library.source(%{uri: "https://piefed.social/post/1"}) == "piefed.social"

    for uri <- [nil, "javascript:alert(1)", "https://a@host.example/post", "http://test.example"] do
      refute Library.source(%{uri: uri})
    end

    assert Reading.label(%{summary: nil, name: "Let&#39;s explore", excerpt: nil}) ==
             "Let's explore"
  end
end
