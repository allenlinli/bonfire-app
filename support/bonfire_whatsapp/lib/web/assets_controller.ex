defmodule Bonfire.WhatsApp.Web.AssetsController do
  use Phoenix.Controller, formats: [:html]

  @external_resource Path.join(__DIR__, "river.jpg")
  @external_resource Path.join(__DIR__, "watch.js")
  @river File.read!(Path.join(__DIR__, "river.jpg"))
  @watch File.read!(Path.join(__DIR__, "watch.js"))

  @doc false
  def river(conn, _), do: asset(conn, "image/jpeg", @river)

  @doc false
  def watch(conn, _), do: asset(conn, "text/javascript", @watch)

  defp asset(conn, type, body) do
    conn
    |> put_resp_content_type(type, nil)
    |> put_resp_header("cache-control", "public, max-age=3600")
    |> send_resp(200, body)
  end
end
