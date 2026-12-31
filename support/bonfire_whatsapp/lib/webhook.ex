defmodule Bonfire.WhatsApp.Webhook do
  @moduledoc "Verify the original bytes before reading any WhatsApp identity or message."
  alias Bonfire.WhatsApp.Flow

  @intent "Quiero entrar o registrarme en Bonfire desde el navegador donde abrí este chat. No reenvíes este mensaje.\n\nBonfire "

  @doc "Build the explicit sign-in request for the signed callback."
  def message(ref), do: @intent <> ref

  @doc "Check Meta's subscription handshake and echo its challenge."
  def verify(%{"hub.mode" => "subscribe", "hub.verify_token" => token, "hub.challenge" => challenge})
      when is_binary(token) and is_binary(challenge) do
    if Plug.Crypto.secure_compare(token, System.fetch_env!("WA_VERIFY_TOKEN")),
      do: {:ok, challenge}, else: :error
  end

  def verify(_), do: :error

  @doc "Process only signed inbound texts addressed to this business number."
  def receive_body(body, ["sha256=" <> signature]) when is_binary(body) do
    expected = :crypto.mac(:hmac, :sha256, System.fetch_env!("WA_APP_SECRET"), body)
               |> Base.encode16(case: :lower)

    with true <- Plug.Crypto.secure_compare(signature, expected),
         {:ok, %{"object" => "whatsapp_business_account", "entry" => entries}} <- Jason.decode(body),
         true <- is_list(entries) do
      phone_id = System.fetch_env!("WA_PHONE_NUMBER_ID")

      for %{"changes" => changes} when is_list(changes) <- entries,
          %{"field" => "messages", "value" => %{
            "messaging_product" => "whatsapp", "metadata" => %{"phone_number_id" => ^phone_id},
            "messages" => messages
          } = value} when is_list(messages) <- changes,
          %{"type" => "text", "text" => %{"body" => @intent <> ref}} = message <- messages,
          Regex.match?(~r/^[a-zA-Z0-9_-]{43}$/, ref) do
        Flow.inbound(ref, sender_id(message, value["contacts"], messages))
      end

      :ok
    else
      _ -> :error
    end
  end

  def receive_body(_, _), do: :error

  # Only use a contact without a matching number if the payload is unambiguous.
  defp sender_id(message, contacts, messages) do
    ids =
      case {message["from"], contacts, messages} do
        {phone, _, _} when is_binary(phone) and phone != "" ->
          for %{"wa_id" => ^phone, "user_id" => id} <- List.wrap(contacts), do: id

        {_, [%{"user_id" => id}], [_]} -> [id]
        _ -> []
      end

    case [message["from_user_id"] | ids] |> Enum.reject(&is_nil/1) |> Enum.uniq() do
      [id] -> id
      _ -> nil
    end
  end
end
