defmodule Bonfire.WhatsApp.Web.WebhookController do
  use Phoenix.Controller, formats: [:html]
  alias Bonfire.WhatsApp.{Delivery, Webhook}

  @doc "Answer the subscription request only when configuration is complete."
  def verify(conn, _) do
    with true <- Delivery.configured?(),
         {:ok, challenge} <- Webhook.verify(conn.query_params) do
      text(conn, challenge)
    else
      _ -> send_resp(conn, 403, "")
    end
  end

  @doc "Reject unsigned events and installations without the raw JSON body reader."
  def receive_event(conn, _) do
    signature = get_req_header(conn, "x-hub-signature-256")

    if Delivery.configured?() and Webhook.receive_body(conn.private[:bonfire_raw_body], signature) == :ok,
      do: send_resp(conn, 200, "OK"), else: send_resp(conn, 403, "")
  end
end
