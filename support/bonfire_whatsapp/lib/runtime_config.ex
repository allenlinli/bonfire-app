defmodule Bonfire.WhatsApp.RuntimeConfig do
  @behaviour Bonfire.Common.ConfigModule

  @doc false
  def config_module, do: true

  @doc "Use Bonfire's email-link form, including its password option, when WhatsApp is configured."
  def config do
    import Config

    if Bonfire.WhatsApp.Delivery.configured?() do
      config :bonfire_ui_me, :login, passwordless_only: true
    end
  end
end
