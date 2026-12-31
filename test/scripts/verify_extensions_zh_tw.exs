# Run via release rpc on the local preview. No external requests or account changes.
defmodule ExtensionTwCheck do
  @backend Bonfire.Common.Localise.Gettext
  def run do
    apps = Application.app_dir(:bonfire) |> Path.dirname() |> Path.join("bonfire*/ebin/bonfire*.app") |> Path.wildcard()
    running = for {app, _, _} <- Application.started_applications(), into: MapSet.new(), do: app
    for path <- apps do
      domain = Path.basename(path, ".app")
      name = String.to_existing_atom(domain)
      {:ok, modules} = :application.get_key(name, :modules)
      missing = Enum.reject(modules, fn mod -> is_list(:code.which(mod)) end)
      [] = missing
      po = Application.app_dir(:bonfire, "priv/localisation/zh_TW/LC_MESSAGES/#{domain}.po")
      messages =
        if File.regular?(po) do
          true = Code.ensure_loaded?(Module.concat(@backend, "T_zh_TW_" <> domain))
          length(Expo.PO.parse_file!(po).messages)
        else
          0
        end
      IO.puts("APP|#{domain}|#{MapSet.member?(running,name)}|#{length(modules)}|#{messages}")
    end
    Gettext.with_locale(@backend, "zh_TW", fn ->
      "我的群組" = Gettext.dgettext(@backend, "bonfire_ui_groups", "My groups")
      :markdown = Bonfire.Editor.Milkdown.output_format()
      true = "1d" in Bonfire.Encrypt.Presecret.supported_durations()
      %{lat: 23, long: 121} = Bonfire.Geolocate.Geolocations.populate_coordinates(%{geom: %{coordinates: {121, 23}}})
      "行事曆（iCal）" = Bonfire.Gatherings.Import.ICal.import_source_label()
      true = is_boolean(Bonfire.UI.Console.ConsoleLive.available?())
      true = is_boolean(Bonfire.Ghost.configured?())
      true = is_list(Bonfire.OpenID.Client.providers())
      {:error, :not_a_ping} = Bonfire.WordPress.XMLRPC.parse_ping("<test/>")
      {:error, :empty_text} = Bonfire.Translation.translate("", "en", "zh-TW", [])
      %{} = Bonfire.Search.normalize_filter_facets(%{})
      Bonfire.Common.Repo = Bonfire.Invite.Links.Integration.repo()
      "新訊息" = Bonfire.WhatsApp.Locale.tr("Mensaje nuevo", "新訊息")
      {:ok, [], nil} = Bonfire.Forums.Catalog.parse(%{"items" => []})
      "relevance" = Bonfire.Forums.Catalog.params("測試", nil)[:sort]
      "/圖.png" = Bonfire.PhotoWall.valid_src("/圖.png")
      {:ok, %{rss: _}} = Bonfire.RSS.parse(~s(<?xml version="1.0"?><rss version="2.0"><channel><title>繁中</title><link>https://example.org/</link><description>測試</description></channel></rss>))
      [%{title: "頻道"}] = Bonfire.YouTube.Provider.subscriptions([%{id: "UC" <> String.duplicate("a", 22), title: "頻道"}])
      {:ok, [%{text: "繁中"}], false} = Bonfire.X.Provider.load("fixture", fn url, _ ->
        if String.ends_with?(url, "/me") do
          {:ok, %{"data" => %{"id" => "1"}}}
        else
          {:ok, %{"data" => [%{"id" => "3","author_id" => "1","created_at" => "2026-01-01","text" => "繁中"}], "includes" => %{"users" => [%{"id" => "1","name" => "測試","username" => "demo"}]}}}
        end
      end)
    end)
    IO.puts("PASS #{length(apps)} packages and local fixtures")
  end
end
ExtensionTwCheck.run()
