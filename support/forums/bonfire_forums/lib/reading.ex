defmodule Bonfire.Forums.Reading do
  @moduledoc "Account-scoped catch-up and search over permitted forum activities."
  import Ecto.Query
  alias Bonfire.Common.{Enums, Repo, Types}
  alias Bonfire.Social.{FeedLoader, Seen}
  alias Bonfire.Forums
  alias Bonfire.Forums.Library
  @page 20

  def term(q) when is_binary(q), do: q |> String.trim() |> String.slice(0, 120)
  def term(_), do: ""

  def page(user, scope, term, unread, cursor, view \\ "list")
  def page(nil, _, _, true, _, _), do: {[], nil}

  def page(user, scope, term, unread, cursor, view) do
    filters = Map.merge(Forums.filters("active"), %{dedup_by_thread: false, time_limit: 0})

    group = permitted(:known_groups, filters, user, scope)
    members = select(group, [activity: a], a.object_id)
    # A remote comment can be readable in Explore without an Announce in
    # the group outbox. Require both the root and the comment to be visible.
    comments =
      permitted(:explore, filters, user, nil)
      |> join(:inner, [activity: a], r in Bonfire.Data.Social.Replied,
        on: r.id == a.object_id and r.thread_id != a.object_id and a.id == a.object_id
      )
      |> where([..., r], r.thread_id in subquery(members) and r.id not in subquery(members))

    rows =
      [group, comments]
      |> Enum.flat_map(&results(&1, user, view, term, unread, cursor))
      |> Enum.sort_by(& &1.id, :desc)

    page = Enum.take(rows, @page)
    next = if length(rows) > @page, do: List.last(page).id
    {Library.decorate(page, user), next}
  end

  defp permitted(feed, filters, user, scope) do
    FeedLoader.feed(feed, filters,
      current_user: user,
      runtime_filters: scope || %{},
      return: :query,
      query_with_deferred_join: false,
      limit: @page + 1
    )
    |> exclude(:preload)
    |> exclude(:select)
    |> exclude(:order_by)
    |> exclude(:distinct)
    |> exclude(:limit)
  end

  defp results(query, user, view, term, unread, cursor) do
    query
    |> join(:left, [activity: a], c in Bonfire.Data.Social.PostContent,
      on: c.id == a.object_id,
      as: :forum_content
    )
    |> join(:left, [activity: a], m in Bonfire.Files.Media,
      on: m.id == a.object_id,
      as: :forum_media
    )
    |> where([forum_content: c, forum_media: m], not is_nil(c.id) or not is_nil(m.id))
    |> join(:left, [activity: a], r in Bonfire.Data.Social.Replied,
      on: r.id == a.object_id,
      as: :forum_reply
    )
    |> join(:left, [activity: a], p in Bonfire.Data.ActivityPub.Peered,
      on: p.id == a.object_id,
      as: :forum_peer
    )
    |> Library.filter(user, view)
    |> matching(term)
    |> unseen(user, unread)
    |> older(cursor)
    |> select([activity: a, forum_content: c, forum_media: m, forum_reply: r, forum_peer: p], %{
      root: type(coalesce(r.thread_id, a.object_id), a.object_id),
      uri: p.canonical_uri,
      id: a.id,
      object: a.object_id,
      name: fragment("coalesce(?, ? #>> '{json_ld,name}')", c.name, m.metadata),
      summary: fragment("coalesce(?, ? #>> '{json_ld,summary}')", c.summary, m.metadata),
      excerpt:
        fragment("left(coalesce(?, ? #>> '{json_ld,content}'), 500)", c.html_body, m.metadata)
    })
    |> distinct(true)
    |> order_by([activity: a], desc: a.id)
    |> limit(^(@page + 1))
    |> Repo.all()
  end

  defp matching(query, ""), do: query

  defp matching(query, term) do
    # Literal substring matching, including user-entered % and _.
    where(
      query,
      [forum_content: c, forum_media: m],
      fragment(
        "strpos(lower(concat_ws(' ', ?, ?, ?, ? #>> '{json_ld,name}', ? #>> '{json_ld,summary}', ? #>> '{json_ld,content}')), lower(?)) > 0",
        c.name,
        c.summary,
        c.html_body,
        m.metadata,
        m.metadata,
        m.metadata,
        type(^term, :string)
      )
    )
  end

  defp unseen(query, _, false), do: query

  defp unseen(query, user, true) do
    subject = Enums.id(Seen.normalize_subject(user))
    table = Types.table_id(Bonfire.Data.Social.Seen)

    if subject && table do
      from([activity: a] in query,
        left_join: edge in Bonfire.Data.Edges.Edge,
        on: edge.subject_id == ^subject and edge.table_id == ^table and edge.object_id == a.id,
        where: is_nil(edge.id)
      )
    else
      where(query, false)
    end
  end

  defp older(query, id) when is_binary(id) do
    if Types.is_uid?(id), do: where(query, [activity: a], a.id < ^id), else: query
  end

  defp older(query, _), do: query

  def label(row) do
    [row.summary, row.name, row.excerpt]
    |> Enum.find_value("", fn value ->
      text =
        (value || "")
        |> String.replace(~r/<[^>]*>/u, " ")
        |> HtmlEntities.decode()
        |> String.trim()

      if text != "", do: String.slice(text, 0, 140)
    end)
  end

  def url(base, sort, term, unread, joined, cursor \\ nil, view \\ "feed") do
    params = [
      sort: sort,
      q: term,
      unread: unread && "1",
      joined: joined && "1",
      before: cursor,
      view: view != "feed" && view
    ]

    base <> "?" <> URI.encode_query(Enum.reject(params, fn {_, v} -> v in [nil, false, ""] end))
  end
end
