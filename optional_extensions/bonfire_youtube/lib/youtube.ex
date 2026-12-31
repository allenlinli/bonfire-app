defmodule Bonfire.YouTube.Provider do
  @moduledoc "Optional YouTube connector for Bonfire RSS. HTTP transport is supplied by the host."
  def oauth,
    do:
      {"https://accounts.google.com/o/oauth2/v2/auth", "https://oauth2.googleapis.com/token",
       "https://www.googleapis.com/auth/youtube.readonly"}

  def enabled?, do: true
  def loopback?, do: true

  def token_options(form, config),
    do: [form: form ++ [client_id: config.id, client_secret: config.secret]]

  def load(token, request), do: channels(token, request, nil, 100, [])

  defp channels(token, request, next, left, acc) do
    query = [mine: true, part: "snippet", maxResults: 50, order: "alphabetical"]
    params = if next, do: Keyword.put(query, :pageToken, next), else: query

    case request.("https://www.googleapis.com/youtube/v3/subscriptions",
           auth: {:bearer, token},
           params: params
         ) do
      {:ok, %{"items" => items} = body} when is_list(items) ->
        rows =
          for %{"snippet" => %{"resourceId" => %{"channelId" => id}, "title" => title}} <- items,
              is_binary(id) and is_binary(title),
              Regex.match?(~r/^UC[a-zA-Z0-9_-]{22}$/, id),
              do: %{title: title, id: id}

        if left > 1 and is_binary(body["nextPageToken"]) do
          channels(token, request, body["nextPageToken"], left - 1, acc ++ rows)
        else
          {:ok, acc ++ rows, is_binary(body["nextPageToken"])}
        end

      _ ->
        {:error, :unavailable}
    end
  end

  def statistics(ids, get) do
    case System.get_env("BONFIRE_RSS_YOUTUBE_API_KEY") do
      key when is_binary(key) and key != "" ->
        response =
          get.(
            "https://www.googleapis.com/youtube/v3/videos?part=statistics&id=" <>
              Enum.join(ids, ","),
            [{"x-goog-api-key", key}]
          )

        for %{"id" => id, "statistics" => stats} <- List.wrap(response["items"]),
            id in ids,
            is_map(stats) do
          {id,
           compact(%{
             "likes" => number(stats["likeCount"]),
             "views" => number(stats["viewCount"]),
             "replies" => number(stats["commentCount"])
           })}
        end

      _ ->
        []
    end
  end

  defp number(v) when is_integer(v) and v >= 0, do: v

  defp number(v) when is_binary(v) and byte_size(v) <= 19 do
    case Integer.parse(v) do
      {n, ""} when n >= 0 -> n
      _ -> nil
    end
  end

  defp number(_), do: nil
  defp compact(map), do: Map.reject(map, fn {_, v} -> is_nil(v) end)

  def subscriptions(rows) do
    for %{id: id, title: title} <- rows,
        is_binary(id),
        is_binary(title),
        Regex.match?(~r/^UC[A-Za-z0-9_-]{22}\z/, id) do
      %{
        url: "https://www.youtube.com/feeds/videos.xml?channel_id=" <> id,
        title: String.slice(title, 0, 200)
      }
    end
  end
end
