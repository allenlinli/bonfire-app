defmodule Bonfire.PhotoWall.MixProject do
  use Mix.Project

  def project do
    [
      app: :bonfire_photo_wall,
      version: "0.2.4",
      elixir: "~> 1.16",
      compilers: Mix.compilers() ++ [:surface],
      deps: [
        {:bonfire_ui_social, git: "https://github.com/bonfire-networks/bonfire_ui_social"},
        {:req, ">= 0.5.0 and < 1.0.0"}
      ]
    ]
  end
end
