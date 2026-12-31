defmodule Bonfire.Forums.Library do
  @moduledoc "Private bookmarks and reply notifications using Bonfire's existing edges."
  import Ecto.Query
  alias Bonfire.Common.{Needles, Repo, Types}
  alias Bonfire.Data.Edges.Edge
  alias Bonfire.Notify.Bells
  alias Bonfire.Social.Bookmarks

  def view(name, true) when name in ~w(saved following), do: name
  def view("list", _), do: "list"
  def view(_, _), do: "feed"

  def filter(query, nil, name) when name in ~w(saved following), do: where(query, false)

  def filter(query, user, "saved") do
    table = Types.table_id(Bookmarks.schema_module())
    where(query, [activity: a], a.object_id in subquery(ids(user, table)))
  end

  def filter(query, user, "following") do
    table = Types.table_id(Bonfire.Notify.Data.Bell)

    where(
      query,
      [activity: a, forum_reply: r],
      coalesce(r.thread_id, a.object_id) in subquery(ids(user, table))
    )
  end

  def filter(query, _, _), do: query

  defp ids(user, table) do
    from(e in Edge, where: e.table_id == ^table and e.subject_id == ^user.id, select: e.object_id)
  end

  def decorate([], _), do: []

  def decorate(rows, nil),
    do: Enum.map(rows, &Map.merge(&1, %{saved: false, following: false, trackable: false}))

  def decorate(rows, user) do
    objects = Enum.map(rows, & &1.object)
    threads = Enum.map(rows, & &1.root) |> Enum.uniq()

    saved =
      ids(user, Types.table_id(Bookmarks.schema_module()))
      |> where([e], e.object_id in ^objects)
      |> Repo.all()

    bells = Bells.enabled_ids(user, threads)
    # Never expose a hidden parent through the controls of a visible reply.
    visible =
      case Needles.many([id: threads], current_user: user, verbs: [:read]) do
        {:ok, items} -> Enum.map(items, & &1.id)
        _ -> []
      end

    Enum.map(rows, fn row ->
      Map.merge(row, %{
        saved: row.object in saved,
        following: row.root in visible and row.root in bells,
        trackable: row.root in visible
      })
    end)
  end

  def change(%{id: _} = user, rows, id, action)
      when is_list(rows) and action in ~w(save unsave watch unwatch) do
    with %{object: object, root: root} <- Enum.find(rows, &(&1.id == id)),
         {:ok, post} <- Needles.get(object, current_user: user, verbs: [:read]),
         {:ok, _} <- apply_change(action, user, post, root) do
      :ok
    else
      _ -> :unavailable
    end
  end

  def change(_, _, _, _), do: :unavailable

  defp apply_change("save", user, post, _), do: Bookmarks.bookmark(user, post)
  defp apply_change("unsave", user, post, _), do: Bookmarks.unbookmark(user, post)

  defp apply_change(action, user, _, id) do
    with {:ok, thread} <- Needles.get(id, current_user: user, verbs: [:read]) do
      if action == "watch", do: Bells.enable(user, thread), else: Bells.disable(user, thread)
    end
  end

  def source(%{uri: uri}) when is_binary(uri) do
    case URI.parse(uri) do
      %URI{scheme: "https", host: host, userinfo: nil} when is_binary(host) and host != "" -> host
      _ -> nil
    end
  end

  def source(_), do: nil
end
