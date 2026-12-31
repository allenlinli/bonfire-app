
# Ocean preview only. Keep user-selected themes and locales available.
config :bonfire, :ui,
  themes_light: ["light", "ocean"],
  themes_dark: ["dark", "ocean-dark"],
  theme: [preferred: :system, instance_theme_light: "ocean", instance_theme: "ocean-dark"]
