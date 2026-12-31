defmodule Bonfire.PhotoWallTest do
  use ExUnit.Case, async: true
  alias Bonfire.PhotoWall
  alias Bonfire.PhotoWall.{Cover, Stock}

  test "captions keep the readable tag without its Markdown URL" do
    assert PhotoWall.caption("今天 [#海邊](/hashtag/海邊)") == "今天 #海邊"
  end

  test "a recognised tag wins over body text" do
    assert Cover.build("去海邊喝咖啡 ＃城市", "1").topic == "city"
    assert Cover.build("forest #Music", "2").topic == "music"
    assert Cover.build("咖啡與書", "3").topic == "coffee"
  end

  test "unknown hashtags never become remote queries and artwork is stable" do
    cover = Cover.build("#私人筆記", "id")
    assert is_nil(cover.topic)
    assert cover == Cover.build("#私人筆記", "id")
    assert cover.sun in 18..81
  end

  test "unknown sensitivity and sensitive content are excluded" do
    row = %{object: %{id: "one", post_content: %{html_body: "text"}}}
    refute PhotoWall.eligible?(row)

    for flag <- [true, %{is_sensitive: true}, :unloaded] do
      refute PhotoWall.eligible?(Map.put(row, :sensitive, flag))
    end

    assert PhotoWall.eligible?(Map.put(row, :sensitive, nil))
    assert PhotoWall.eligible?(Map.put(row, :sensitive, %{is_sensitive: false}))
  end

  test "unsafe attachment sources are ignored" do
    for src <- ["javascript:x", "//other", "data:image/png", nil],
        do: refute(PhotoWall.valid_src(src))

    assert PhotoWall.valid_src({:ok, "/files/photo"}) == "/files/photo"
  end

  test "only Pexels photo and credit URLs are accepted" do
    row = %{
      "src" => %{"large" => "https://images.pexels.com/photos/1/a.jpg"},
      "url" => "https://www.pexels.com/photo/one-1/",
      "photographer" => "A"
    }

    assert [%{name: "A"}] = Stock.parse(row)
    assert [] == Stock.parse(%{row | "url" => "https://example.org"})
  end

  test "an original always outranks stock, missing results keep local artwork" do
    tile = %{src: "/photo", cover: Cover.build("#ocean", "abc")}
    photos = %{"ocean" => [%{name: "A"}]}
    assert Stock.pick(tile, photos) == nil
    assert Stock.pick(%{tile | src: nil}, photos) == %{name: "A"}
    assert Stock.pick(%{tile | src: nil}, %{}) == nil
  end
end
