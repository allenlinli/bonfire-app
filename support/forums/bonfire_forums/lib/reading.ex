defmodule Bonfire.Forums.Reading do
  @moduledoc "Account-scoped catch-up and search over permitted forum activities."
  import Ecto.Query
  alias Bonfire.Common.{Enums, Repo, Types}
  alias Bonfire.Social.{FeedLoader, Seen}
  alias Bonfire.Forums
  @page 20

  def term(q) when is_binary(q), do: q |> String.trim() |> String.slice(0, 120)
  def term(_), do: ""

  def page(nil, _, _, true, _), do: {[], nil}

  def page(user, scope, term, unread, cursor) do
    filters = Map.merge(Forums.filters("active"), %{dedup_by_thread: false, time_limit: 0})

    rows =
      FeedLoader.feed(:known_groups, filters,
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
      |> join(:inner, [activity: a], c in Bonfire.Data.Social.PostContent,
        on: c.id == a.object_id,
        as: :forum_content
      )
      |> matching(term)
      |> unseen(user, unread)
      |> older(cursor)
      |> select([activity: a, forum_content: c], %{
        id: a.id,
        object: a.object_id,
        name: c.name,
        summary: c.summary,
        excerpt: fragment("left(?, 500)", c.html_body)
      })
      |> distinct(true)
      |> order_by([activity: a], desc: a.id)
      |> limit(^(@page + 1))
      |> Repo.all()

    page = Enum.take(rows, @page)
    next = if length(rows) > @page, do: List.last(page).id
    {page, next}
  end

  defp matching(query, ""), do: query

  defp matching(query, term) do
    # Literal substring matching, including user-entered % and _.
    where(
      query,
      [forum_content: c],
      fragment(
        "strpos(lower(concat_ws(' ', ?, ?, ?)), lower(?)) > 0",
        c.name,
        c.summary,
        c.html_body,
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
      text = (value || "") |> String.replace(~r/<[^>]*>/u, " ") |> String.trim()
      if text != "", do: String.slice(text, 0, 140)
    end)
  end

  def url(base, sort, term, unread, joined, cursor \\ nil) do
    params = [sort: sort, q: term, unread: unread && "1", joined: joined && "1", before: cursor]
    base <> "?" <> URI.encode_query(Enum.reject(params, fn {_, v} -> v in [nil, false, ""] end))
  end
end
