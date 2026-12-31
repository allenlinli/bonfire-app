defmodule Bonfire.Forums.MixProject do
  use Mix.Project

  def project do
    [
      app: :bonfire_forums,
      version: "0.3.0",
      elixir: "~> 1.16",
      compilers: Mix.compilers() ++ [:surface],
      deps: [
        {:bonfire_ui_groups, git: "https://github.com/bonfire-networks/bonfire_ui_groups"},
        {:bonfire_ui_social, git: "https://github.com/bonfire-networks/bonfire_ui_social"},
        {:bonfire_federate_activitypub,
         git: "https://github.com/bonfire-networks/bonfire_federate_activitypub"},
        {:bonfire_notify, git: "https://github.com/bonfire-networks/bonfire_notify"},
        {:html_entities, "~> 0.5"},
        {:jason, "~> 1.4"},
        {:req, "~> 0.6"}
      ]
    ]
  end
end
