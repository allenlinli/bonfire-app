# Only fixture data is passed to the connector callbacks. No external requests.
alias Bonfire.RSS.{Source, Accounts}
for service <- ["youtube", "x"] do
  IO.puts("#{service} configured=#{not is_nil(Accounts.config(service))}")
end
IO.puts("translation configured=#{Bonfire.Translation.any_adapter_configured?([])}")
IO.puts("WhatsApp configured=#{Bonfire.WhatsApp.Delivery.configured?()}")
IO.puts("Ghost configured=#{Bonfire.Ghost.configured?()}")
IO.puts("OpenID providers=#{length(Bonfire.OpenID.Client.providers())}")
xml = ~s(<rss version="2.0"><channel><title>測試</title><link>https://example.org/</link><description>繁中</description><item><title>繁體中文</title><link>https://example.org/1</link></item></channel></rss>)
id = "UC" <> String.duplicate("a", 22)
for {name, source, expected} <- [
  {"YouTube","https://youtube.com/channel/" <> id, "https://www.youtube.com/feeds/videos.xml?channel_id=" <> id},
  {"PeerTube","https://video.example.org/c/demo","https://video.example.org/feeds/videos.xml?videoChannelName=demo"},
  {"Bluesky","https://bsky.app/profile/demo.example.org","https://bsky.app/profile/demo.example.org/rss"},
  {"RSS","https://example.org/rss","https://example.org/rss"}
] do
  {:ok, %{entries: [%{title: "繁體中文"}]}} = Source.discover(source, fn ^expected -> {:ok,{expected,xml}} end)
  {:error, :offline} = Source.discover(source, fn ^expected -> {:error,:offline} end)
  IO.puts("PASS #{name} discovery, parsing and offline result")
end
video = %{"uri" => "/videos/123", "privacy" => %{"view" => "anybody"}, "name" => "影片"}
{:ok, %{entries: [%{title: "影片"}]}} = Bonfire.RSS.Providers.Vimeo.vimeo_items([video,video,%{}],"user123")
{:error,:vimeo_url} = Source.discover("https://vimeo.com/")
IO.puts("PASS Vimeo deduplication and invalid channel")
post = %{"shortcode" => "abc", "created_at" => "2026-01-01T01:00:00Z", "is_sensitive" => false,"caption" => "短片"}
{:ok, %{entries: [%{title: "短片"}]}} = Source.discover("https://loops.video/@test", fn url ->
  body = if String.ends_with?(url, "/test"), do: %{"id" => "12"}, else: [post, post]
  {:ok, {url, Jason.encode!(%{data: body})}}
end)
{:error,:loops} = Source.discover("https://loops.video/@test", fn _ -> {:error,:offline} end)
IO.puts("PASS Loops profile, feed, deduplication and offline result")
{:ok, rows, false} = Bonfire.YouTube.Provider.load("fixture",fn _,opts ->
 if opts[:params][:pageToken] == "next" do
   {:ok,%{"items" => []}}
 else
   {:ok,%{"items" => [%{"snippet" => %{"resourceId" => %{"channelId" => id}, "title" => "頻道"}}], "nextPageToken" => "next"}}
 end
end)
[%{title: "頻道"}] = Bonfire.YouTube.Provider.subscriptions(rows)
for mod <- [Bonfire.YouTube.Provider,Bonfire.X.Provider] do
  {:error,:unavailable} = mod.load("fixture",fn _,_ -> {:error,:offline} end)
end
IO.puts("PASS YouTube pagination, YouTube and X offline")
Gettext.with_locale(Bonfire.Common.Localise.Gettext,"zh_TW",fn ->
  alias Bonfire.Gatherings.Import.{ICal,Eventbrite,Spektrix}
  true = String.contains?(Bonfire.WordPress.Import.WXR.import_source_label(),"匯出")
  ping = "<methodCall><methodName>weblogUpdates.ping</methodName><params><param><value><string>測試站</string></value></param><param><value><string>https://example.org/</string></value></param></params></methodCall>"
  {:ok, %{home_url: "https://example.org/"}} = Bonfire.WordPress.XMLRPC.parse_ping(ping)
  {:error,:not_a_ping} = Bonfire.WordPress.XMLRPC.parse_ping("<test/>")
  IO.puts("PASS WordPress label and XML notifications")
  true = Bonfire.Ghost.AdminAPI.staff_active?(%{"status"=>"active"})
  false = Bonfire.Ghost.AdminAPI.staff_active?(%{"status"=>"inactive"})
  IO.puts("PASS Ghost staff status")
  [{80, url}] = ICal.detect_link("https://calendar.google.com/calendar/embed?src=events%40example.org", %{})
  true = String.ends_with?(url, ".ics")
  [{95, "https://www.meetup.com/test/events/ical/"}] = ICal.detect_link("https://www.meetup.com/Test/", %{})
  IO.puts("PASS Google Calendar and Meetup links")
  {95,_} = Eventbrite.detect_link("https://www.eventbrite.com/o/demo-12345678", %{})
  {:error,msg} = Eventbrite.stage_link(nil, [])
  true = Regex.match?(~r/[一-龥]/u,msg)
  IO.puts("PASS Eventbrite organiser and localized error")
  {:ok,_} = Spektrix.booking_site("https://tickets.example.org/")
  {:error,msg} = Spektrix.booking_site("no address")
  true = Regex.match?(~r/[一-龥]/u,msg)
  IO.puts("PASS Spektrix booking site and localized error")
end)

# Exercise only the view. No WhatsApp, email or account actions are invoked.
Gettext.with_locale(Bonfire.Common.Localise.Gettext, "zh_TW", fn ->
  template = fn stage, error ->
    page = Bonfire.WhatsApp.Web.Page.render(%{
      stage: stage, error: error, token: nil, signed_in: stage == :signed_in,
      challenge: %{username: "demo", email: "demo@example.org", id: nil},
      extra: nil, app: "Bonfire", link: nil, form: Phoenix.Component.to_form(%{})
    })
    html = page |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()
    true = String.contains?(html, "lang=\"zh-TW\"")
    false = String.contains?(html, "WhatsApp verificado")
    true = Regex.match?(~r/<h1>[^<]*[一-龥]/u, html)
    html
  end
  for stage <- [:start,:waiting,:received,:profile,:email,:device,:confirm,:confirm_device,:link,:signed_in,:failed] do
    html = template.(stage,nil)
    if stage in [:profile,:email,:device], do: true = String.contains?(html, "WhatsApp 已驗證")
    IO.puts("PASS WhatsApp view #{stage}")
  end
  for reason <- [:unavailable,:expired,:limit,:invalid_profile,:native_login,:conflict,:registration,:delivery,:other] do
    html = template.(:start,reason)
    true = Regex.match?(~r/role="alert">[^<]*[一-龥]/u,html)
    IO.puts("PASS WhatsApp alert #{reason}")
  end
end)
