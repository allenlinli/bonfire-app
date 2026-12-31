defmodule Bonfire.Forums.Catalog do
  @moduledoc "Explicit, server-side searches of the public Threadiverse Catalog."
  @url "https://catalog.catodon.rocks/api/v1/forums"
  @max 4 * 1024 * 1024

  def enabled?, do: Application.get_env(:bonfire_forums, :catalog, true) == true

  def params(term, cursor) do
    params = [limit: 20, nsfw: "exclude", sort: "active"]
    params = if term == "", do: params, else: Keyword.merge(params, q: term, sort: "relevance")
    if cursor, do: Keyword.put(params, :cursor, cursor), else: params
  end

  def fetch(term, cursor) do
    with true <- enabled?(),
         {:ok, %{status: 200, body: body}} when is_binary(body) <-
           Req.get(@url,
             params: params(term, cursor),
             retry: false,
             redirect: false,
             connect_options: [timeout: 5000],
             receive_timeout: 5000,
             compressed: false,
             decode_body: false,
             into: &collect/2
           ),
         {:ok, page} <- Jason.decode(body) do
      parse(page)
    else
      _ -> {:error, :unavailable}
    end
  end

  defp collect({:data, chunk}, {request, response}) do
    body = response.body || ""

    if byte_size(body) + byte_size(chunk) <= @max do
      {:cont, {request, %{response | body: body <> chunk}}}
    else
      {:halt, {request, %{response | body: nil}}}
    end
  end

  def parse(%{"items" => items} = page) when is_list(items) do
    forums =
      for %{"actor_uri" => uri, "instance" => host, "nsfw" => false, "handle" => handle} = item <-
            Enum.take(items, 20),
          is_binary(handle),
          is_binary(host),
          valid_actor?(uri, host) do
        %{
          uri: uri,
          handle: handle,
          title: label(item["title"], handle),
          software: label(item["software"], "ActivityPub"),
          subscribers: count(item["subscribers"])
        }
      end

    next = page["next_cursor"]
    {:ok, forums, if(is_binary(next) and byte_size(next) in 1..1024, do: next)}
  end

  def parse(_), do: {:error, :invalid_page}

  defp valid_actor?(uri, host) when is_binary(uri) and byte_size(uri) <= 2048 do
    String.match?(host, ~r/\A[a-z0-9.-]+\.[a-z]{2,}\z/i) and
      not String.contains?(uri, ["\\", " ", "\r", "\n", "\t"]) and
      match?(
        {:ok, %URI{scheme: "https", host: ^host, userinfo: nil, port: 443, fragment: nil}},
        URI.new(uri)
      )
  end

  defp valid_actor?(_, _), do: false
  defp label(value, _) when is_binary(value) and value != "", do: String.slice(value, 0, 160)
  defp label(_, fallback), do: fallback
  defp count(n) when is_integer(n) and n >= 0, do: n
  defp count(_), do: nil
end
