
# Ocean preview only. Keep user-selected themes and locales available.
config :bonfire, :ui,
  themes_light: ["light", "ocean"],
  themes_dark: ["dark", "ocean-dark"],
  theme: [preferred: :system, instance_theme_light: "ocean", instance_theme: "ocean-dark"]
config :bonfire_ui_common, :error_locale, "zh-TW"

config :bonfire, :ui,
  theme: [
    instance_tagline: "聯邦網路上的一處交流空間",
    instance_description: "這是供測試使用的 Bonfire 示範站。",
    instance_welcome: [
      description: "本站使用 [Bonfire](https://bonfirenetworks.org) 建置。你可以用這套聯邦社群工具自訂並自行架設線上空間。"
    ]
  ]
