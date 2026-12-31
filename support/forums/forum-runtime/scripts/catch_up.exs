# Local reader fallback. Read only the latest public, origin-hosted entries of
# these known groups. No discovery, voting, following or posting here.
defmodule ForumCatchUp do
  use GenServer
  import Ecto.Query

  @groups ~w(https://programming.dev/c/linux https://piefed.social/c/fediverse https://sh.itjust.works/c/test https://tarte.nuage-libre.fr/c/testpiefed https://community.nodebb.org/category/4)
  @daily %{
    "https://programming.dev/c/linux" =>
      {"https://programming.dev/api/v3", ~r{^https://programming[.]dev/post/([0-9]+)$}},
    "https://piefed.social/c/fediverse" =>
      {"https://piefed.social/api/alpha", ~r{^https://piefed[.]social/c/[^/]+/p/([0-9]+)(?:/|$)}}
  }
  @public "https://www.w3.org/ns/activitystreams#Public"

  def start do
    "http://localhost:4092" = Bonfire.Web.Endpoint.url()
    GenServer.start(__MODULE__, nil, name: __MODULE__)
  end

  def init(_) do
    send(self(), :tick)
    {:ok, %{}}
  end

  def handle_info(:tick, _) do
    status = run()
    Process.send_after(self(), :tick, :timer.minutes(15))
    {:noreply, {DateTime.utc_now(), status}}
  end

  def run do
    {:ok, user} = Bonfire.Me.Users.by_username("forumtester")

    @groups
    |> Task.async_stream(fn group -> {group, sync(group, user)} end,
      timeout: 90_000,
      on_timeout: :kill_task
    )
    |> Enum.to_list()
  end

  defp sync(group, user) do
    outbox = group <> "/outbox"

    with {:ok, %{data: %{"type" => "Group", "outbox" => ^outbox}}} <-
           ActivityPub.Actor.get_cached(ap_id: group),
         {:ok, _, :full} <- visible_group(group, user),
         {:ok, page} <- fetch(outbox),
         {:ok, entries} <- latest(page, outbox) do
      daily = Map.get(@daily, group)

      selected =
        entries |> Enum.filter(&eligible?(&1, group)) |> Enum.take(if daily, do: 5, else: 3)

      topics = Enum.map(Enum.reverse(selected), &import_one(&1, user))
      # This sample is independent of private bookmarks and bells.
      replies =
        if daily do
          selected |> Enum.take(2) |> Enum.map(&comments(&1, daily, user))
        else
          []
        end

      %{topics: topics, replies: replies}
    else
      _ -> :unavailable
    end
  end

  defp comments(
         %{"actor" => group, "object" => %{"object" => %{"id" => root}}},
         {api, pattern},
         user
       ) do
    with [_, id] <- Regex.run(pattern, root),
         true <- announced?(group, root),
         {:ok, %{"comments" => entries}} when is_list(entries) <-
           fetch(api <> "/comment/list?post_id=#{id}&sort=New&limit=30", "application/json") do
      host = URI.parse(group).host

      entries
      |> Enum.flat_map(fn
        %{"comment" => %{"ap_id" => uri, "post_id" => post, "path" => path} = c}
        when is_binary(uri) and is_binary(path) ->
          if to_string(post) == id and c["deleted"] != true and c["removed"] != true and
               Regex.match?(~r/^0[.][0-9]+$/, path) and
               String.starts_with?(uri, "https://#{host}/comment/") and
               Regex.match?(~r{^https://[^/]+/comment/[0-9]+$}, uri), do: [uri], else: []

        _ ->
          []
      end)
      |> Enum.uniq()
      |> Enum.take(2)
      |> Enum.map(&comment(&1, root, group, user))
    else
      _ -> :unavailable
    end
  end

  defp comment(uri, root, group, user) do
    with false <- match?({:ok, _}, ActivityPub.Object.get_cached(ap_id: uri)),
         {:ok,
          %{"id" => ^uri, "type" => "Note", "inReplyTo" => ^root, "audience" => ^group} = data} <-
           fetch(uri),
         :public <-
           if(@public in List.wrap(data["to"]) and data["sensitive"] in [nil, false],
             do: :public,
             else: :restricted
           ),
         {:ok, %{data: %{"id" => ^uri, "inReplyTo" => ^root}}} <-
           ActivityPub.Federator.Fetcher.fetch_object_from_id(uri,
             user_id: user.id,
             fetch_replies: false
           ) do
      :processed
    else
      true -> :already_seen
      _ -> :skipped
    end
  end

  defp fetch(url, accept \\ "application/activity+json") do
    with {:ok, %{status: 200, body: body}} when is_binary(body) and byte_size(body) <= 4_194_304 <-
           Req.get(url,
             headers: [accept: accept],
             decode_body: false,
             redirect: false,
             retry: false,
             receive_timeout: 12_000
           ) do
      Jason.decode(body)
    else
      _ -> :unavailable
    end
  end

  defp latest(%{"last" => last}, outbox) when is_binary(last) do
    with true <- String.starts_with?(last, outbox <> "?page="),
         true <- Regex.match?(~r/^\d{1,8}$/, String.replace_prefix(last, outbox <> "?page=", "")),
         {:ok, %{"partOf" => ^outbox, "orderedItems" => items}} when is_list(items) <- fetch(last) do
      {:ok, Enum.reverse(items)}
    end
  end

  defp latest(%{"id" => outbox, "orderedItems" => items}, outbox) when is_list(items),
    do: {:ok, items}

  defp latest(_, _), do: :unavailable

  def eligible?(
        %{
          "type" => "Announce",
          "id" => id,
          "actor" => group,
          "object" => %{
            "type" => "Create",
            "object" => %{"id" => uri, "type" => type, "audience" => group} = post
          }
        },
        group
      )
      when group in @groups and type in ["Article", "Page", "Note"] and is_binary(uri) and
             is_binary(id) do
    prefix = "https://" <> URI.parse(group).host <> "/"

    String.starts_with?(id, prefix) and String.starts_with?(uri, prefix) and
      post["sensitive"] in [nil, false] and @public in List.wrap(post["to"])
  end

  def eligible?(_, _), do: false

  # Some outboxes mint a fresh Announce id on each request.
  defp announced?(group, uri) do
    Bonfire.Common.Repo.exists?(
      from(a in ActivityPub.Object,
        where:
          fragment(
            "? @> ?::jsonb",
            a.data,
            ^%{"type" => "Announce", "actor" => group, "object" => uri}
          )
      )
    )
  end

  defp import_one(
         %{"id" => id, "actor" => group, "object" => %{"object" => %{"id" => uri}}} = entry,
         user
       ) do
    opts = [user_id: user.id, fetch_replies: false]

    with false <- announced?(group, uri),
         false <- match?({:ok, _}, ActivityPub.Object.get_cached(ap_id: id)),
         {:ok, %{data: %{"id" => ^uri, "audience" => ^group} = data}} <-
           ActivityPub.Federator.Fetcher.fetch_object_from_id(uri, opts),
         :public <-
           if(@public in List.wrap(data["to"]) and data["sensitive"] in [nil, false],
             do: :public,
             else: :restricted
           ),
         {:ok, _} <-
           ActivityPub.Federator.Transformer.handle_incoming(%{entry | "object" => uri}, opts) do
      :processed
    else
      true -> :already_seen
      _ -> :skipped
    end
  end

  defp visible_group(group, user) do
    with {:ok, id} <- Bonfire.Forums.resolve(user, group),
         do: Bonfire.Forums.open(user, id)
  end
end
