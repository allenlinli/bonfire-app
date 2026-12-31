defmodule Bonfire.PhotoWall do
  alias Bonfire.Common.{Media, Text}
  alias Bonfire.Boundaries
  alias Bonfire.Boundaries.BlockKeywords
  alias Bonfire.Files.{RemoteMedia, RemoteMediaPresets}
  alias Bonfire.PhotoWall.Cover

  def page(user, feed, cursor) when not is_nil(user) and feed in [:my, :explore, :articles] do
    opts = [
      current_user: user,
      limit: 24,
      preload: [:with_subject, :with_post_content, :with_media, :with_replied]
    ]

    opts = if cursor, do: Keyword.put(opts, :after, cursor), else: opts

    filters = %{
      activity_types: [:create],
      object_types: if(feed == :articles, do: ["article"], else: [Bonfire.Data.Social.Post]),
      exclude_activity_types: [:reply]
    }

    case Bonfire.Social.FeedLoader.feed(feed, filters, opts) do
      %{edges: edges, page_info: info} ->
        rows =
          edges
          |> Enum.map(&Map.get(&1, :activity, &1))
          |> Enum.filter(&eligible?/1)
          |> Enum.uniq_by(& &1.object.id)
          |> Bonfire.Common.Repo.preload([:like_count, :boost_count])

        {:ok, tiles(rows, user), next_cursor(info)}

      _ ->
        :error
    end
  end

  def page(_, _, _), do: :error

  defp next_cursor(%{has_next_page: false}), do: nil
  defp next_cursor(%{final_cursor: final}) when final not in [nil, false], do: nil
  defp next_cursor(info), do: Map.get(info, :end_cursor)

  def eligible?(%{object: %{id: id, post_content: %{html_body: _}}, sensitive: flag})
      when is_binary(id) do
    flag in [nil, false] or match?(%{is_sensitive: value} when value in [nil, false], flag)
  end

  def eligible?(_), do: false

  defp tiles([], _), do: []

  defp tiles(rows, user) do
    permissions = Boundaries.boundaries_on_objects(Enum.map(rows, & &1.object.id), user)
    lists = BlockKeywords.block_keywords_lists(current_user: user)

    for row <- rows,
        boundary = Map.get(permissions, row.object.id),
        Bonfire.UI.Social.ActivityLive.can_read?(user, boundary),
        content = row.object.post_content,
        fields = [content.name, content.summary, content.html_body],
        is_nil(lists) or is_nil(BlockKeywords.verdict(fields, lists)) do
      text = fields |> Enum.filter(&is_binary/1) |> Enum.join(" ") |> Text.text_only()
      text = caption(text)
      pictures = images(row, boundary)

      creator = if row.subject_id == user.id, do: user, else: row.subject

      %{
        activity: row,
        creator: creator,
        boundary: boundary,
        replies: Bonfire.UI.Social.Activity.ActionsLive.count(row.replied),
        id: row.object.id,
        author:
          get_in(creator, [Access.key(:profile), Access.key(:name)]) ||
            get_in(creator, [Access.key(:character), Access.key(:username)]),
        caption: String.slice(text, 0, 100),
        cover: Cover.build(text, row.object.id),
        src: List.first(pictures),
        count: length(pictures)
      }
    end
  end

  defp images(row, boundary) do
    media =
      Enum.find([Map.get(row, :media), Map.get(row.object, :media)], [], &match?([_ | _], &1))

    media =
      if media != [] and Code.ensure_loaded?(RemoteMediaPresets) and
           Code.ensure_loaded?(RemoteMedia) do
        scope = RemoteMediaPresets.scope(boundary, Bonfire.Data.Social.Post)
        media |> RemoteMedia.mark_pending(scope) |> Enum.reject(&RemoteMedia.pending?/1)
      else
        media
      end

    {primary, rest} = Bonfire.Files.split_primary_image(media)

    for %{media_type: "image/" <> _} = file <- List.wrap(primary) ++ rest,
        url = valid_src(Media.thumbnail_url(file)) || valid_src(Media.media_url(file)),
        do: url
  end

  def caption(text) do
    (text || "")
    |> String.replace(~r/\[(#[^\]\n]+)\]\([^)]+\)/u, "\\1")
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  def valid_src({:ok, src}), do: valid_src(src)
  def valid_src("//" <> _), do: nil
  def valid_src("/" <> _ = src), do: src
  def valid_src("https://" <> _ = src), do: src
  def valid_src(_), do: nil
end
