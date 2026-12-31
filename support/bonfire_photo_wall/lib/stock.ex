defmodule Bonfire.PhotoWall.Stock do
  @moduledoc "A fixed shared catalogue. No reader, article, or tag is sent to the provider."
  alias Bonfire.PhotoWall.Cover

  def enabled?, do: key() != ""
  defp key, do: String.trim(System.get_env("PEXELS_API_KEY", ""))

  def catalogue do
    if enabled?() do
      :global.trans(
        {__MODULE__, self()},
        fn ->
          now = System.monotonic_time(:second)

          case :persistent_term.get(__MODULE__, nil) do
            {until, photos} when until > now ->
              photos

            _ ->
              photos =
                Cover.topics()
                |> Task.async_stream(&search/1,
                  max_concurrency: 4,
                  timeout: 8000,
                  on_timeout: :kill_task
                )
                |> Enum.flat_map(fn
                  {:ok, {topic, [_ | _] = results}} -> [{topic, results}]
                  _ -> []
                end)
                |> Map.new()

              ttl = if photos == %{}, do: 900, else: 86400
              :persistent_term.put(__MODULE__, {now + ttl, photos})
              photos
          end
        end,
        [node()]
      )
    else
      %{}
    end
  end

  defp search(topic) do
    case Req.get("https://api.pexels.com/v1/search",
           headers: [{"authorization", key()}],
           params: [query: topic, orientation: "portrait", per_page: 15],
           retry: false,
           redirect: false,
           receive_timeout: 5000
         ) do
      {:ok, %{status: 200, body: %{"photos" => results}}} when is_list(results) ->
        {topic, Enum.flat_map(results, &parse/1)}

      _ ->
        {topic, []}
    end
  end

  def parse(%{
        "src" => %{"large" => "https://images.pexels.com/photos/" <> _ = src},
        "url" => "https://www.pexels.com/photo/" <> _ = url,
        "photographer" => name
      })
      when is_binary(name), do: [%{src: src, url: url, name: name}]

  def parse(_), do: []

  def pick(%{src: nil, cover: %{topic: topic, seed: seed}}, catalogue) do
    case Map.get(catalogue, topic, []) do
      [] -> nil
      photos -> Enum.at(photos, rem(seed, length(photos)))
    end
  end

  def pick(_, _), do: nil
end
