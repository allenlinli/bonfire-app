defmodule Bonfire.Forums do
  @moduledoc "Reader-scoped forum discovery and discussion feeds backed by Bonfire Groups."
  alias Bonfire.Classify.Categories
  alias Bonfire.Federate.ActivityPub.AdapterUtils

  def sort(value) when value in ~w(active new), do: value
  def sort(_), do: "hot"

  # A nil sort with thread deduplication is Bonfire's latest-thread-activity query.
  def filters("active") do
    %{
      sort_by: nil,
      dedup_by_thread: true,
      exclude_activity_types: [:like, :vote, :follow, :flag]
    }
  end

  def filters(sort) do
    roots = %{
      dedup_by_thread: false,
      exclude_activity_types: [:like, :vote, :follow, :flag, :reply]
    }

    case sort do
      "new" -> Map.put(roots, :sort_by, :date_created)
      "hot" -> Map.merge(roots, %{sort_by: :popularity_score, time_limit: 7})
    end
  end

  def discover(user, term, cursor) do
    opts = [current_user: user, limit: 20]
    opts = if cursor, do: Keyword.put(opts, :after, cursor), else: opts

    case Categories.list([:default, type: :group, search: term], opts) do
      %{edges: groups, page_info: info} ->
        {groups, next_cursor(info)}

      _ ->
        {[], nil}
    end
  end

  defp next_cursor(%{end_cursor: cursor} = info) do
    if !Map.get(info, :final_cursor) and Map.get(info, :has_next_page, true),
      do: List.first(List.wrap(cursor))
  end

  defp next_cursor(_), do: nil

  def open(user, id) when is_binary(id) do
    with true <- Bonfire.Common.Types.is_uid?(id),
         {:ok, %{type: :group} = group, mode} when mode in [:full, :preview] <-
           Categories.get_visible(id, user) do
      {:ok, group, mode}
    else
      _ -> {:error, :unavailable}
    end
  end

  def open(_, _), do: {:error, :unavailable}

  def resolve(user, uri) do
    with {:ok, %Bonfire.Classify.Category{type: :group, id: id}} <-
           AdapterUtils.get_by_url_ap_id_or_username(uri, user_id: user.id),
         {:ok, group, _mode} <- open(user, id) do
      {:ok, group.id}
    else
      _ -> {:error, :unavailable}
    end
  end

  def scope(user, group) do
    topics = Categories.list_topics_for_groups([group], current_user: user)
    ids = Categories.group_feed_ids(group, Map.get(topics, group.id, []))
    %{in_groups: [:feed_ids], feed_ids: ids}
  end

  def title(group),
    do:
      get_in(group, [Access.key(:profile), Access.key(:name)]) ||
        get_in(group, [Access.key(:character), Access.key(:username)]) || group.id
end
