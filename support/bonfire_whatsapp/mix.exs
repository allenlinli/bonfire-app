defmodule Bonfire.WhatsApp.MixProject do
  use Mix.Project

  def application, do: [mod: {Bonfire.WhatsApp.Application, []}]

  def project do
    [
      app: :bonfire_whatsapp,
      version: "0.1.0",
      elixir: "~> 1.16",
      deps: [
        {:bonfire_ui_me, git: "https://github.com/bonfire-networks/bonfire_ui_me"},
        {:bonfire_mailer, git: "https://github.com/bonfire-networks/bonfire_mailer"}
      ]
    ]
  end
end
