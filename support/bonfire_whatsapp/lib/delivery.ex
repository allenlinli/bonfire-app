defmodule Bonfire.WhatsApp.Delivery do
  @moduledoc "Only email delivery is required. WhatsApp verification uses inbound messages."

  @doc "Require both the Meta callback and delivery settings before advertising sign-in."
  def configured? do
    Enum.all?(~w(WA_APP_SECRET WA_VERIFY_TOKEN WA_BUSINESS_ID WA_PHONE_NUMBER_ID),
      &(System.get_env(&1) not in [nil, ""])) and
      Regex.match?(~r/^[1-9][0-9]{6,14}$/, System.get_env("WA_BUSINESS_NUMBER", ""))
  end

  @doc "Deliver a browser-bound verification link through the instance mailer."
  def email(address, link) do
    mail =
      Swoosh.Email.new()
      |> Swoosh.Email.subject("Confirma tu correo en #{Bonfire.Mailer.app_name()}")
      |> Swoosh.Email.text_body("""
      Para continuar con WhatsApp, abre el enlace en el navegador donde empezaste.
      Caduca en 15 minutos.

      #{link}

      Si no lo solicitaste, ignora este mensaje.
      """)

    case Bonfire.Mailer.send_now(mail, address) do
      {:ok, _} -> :ok
      _ -> :error
    end
  end
end
