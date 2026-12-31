Code.require_file("deps.exs", __DIR__)
File.cd!(Path.expand("../bonfire_forums", __DIR__))
Application.put_env(:phoenix,:json_library,Jason)
Application.put_env(:forum_preview,Demo.Endpoint,
  url: [host: "127.0.0.1"], http: [ip: {127,0,0,1},port: 4123],
  server: true, adapter: Bandit.PhoenixAdapter, pubsub_server: Demo.PubSub,
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(64)),
  live_view: [signing_salt: "forums-demo"], render_errors: [formats: [html: Demo.Error]])
defmodule Demo.Error do
 def render(_, _), do: "Preview unavailable"
end
defmodule LivePlugs do
 def on_mount(_,_,_,socket), do: {:cont,socket}
end
defmodule Bonfire.UI.Common.Web do
 defmacro __using__(_) do
  quote do
   use Surface.LiveView
   alias Surface.Components.Dynamic.LiveComponent, as: StatefulComponent
   import Phoenix.Component, only: [assign: 2]
   import Bonfire.UI.Common.Web
  end
 end
 defmacro declare_extension(_, _), do: nil
 defmacro declare_nav_link(_, _), do: nil
 def current_user(_), do: %{id: "preview"}
 def e(g,_,_,_), do: g.character.username
 def maybe_component(m,_), do: m
 def l(text), do: Map.get(%{
 "Forums"=>"論壇","Discussions"=>"討論","Explore & Search"=>"探索與搜尋","Joined"=>"已加入","Manage or create groups"=>"管理群組",
 "Hot"=>"熱門","New"=>"最新","Active"=>"活躍","Popular threads from the last seven days."=>"過去七天最受歡迎的討論。","Threads with the most recent activity."=>"最近有新回覆的討論優先。","Newest threads first."=>"依主題發表時間排序。","Like to upvote. Like again to undo."=>"按 ▲ 推文，再按一次即可取消。",
 "Known forums"=>"站內已知論壇","Search"=>"搜尋","Forum name or handle"=>"搜尋論壇名稱或帳號","Search Catodon"=>"搜尋 Catodon","Loading…"=>"載入中…","Next catalog page"=>"下一頁","Open in Bonfire"=>"查看來源","subscribers"=>"位訂閱者","No matching forums here."=>"站內沒有相符的論壇。","No matching remote forums."=>"目錄沒有相符的論壇。",
 "Searching sends the current search term to catalog.catodon.rocks. Opening a forum contacts its server."=>"按下搜尋才會將已提交的關鍵字傳給 catalog.catodon.rocks。預覽版可查看來源，未連接聯邦帳號。",
 "Join or post"=>"加入或發文","Review submissions"=>"待審投稿","Members"=>"成員","Moderation settings"=>"管理設定"
 },text,text)
end
defmodule Bonfire.Classify.Category do
 defstruct [:id,:type,:profile,:character]
end
defmodule Bonfire.Classify.Categories do
 def groups do
  for {id,title} <- [{"linux","Linux 自由軟體"},{"photo","街頭攝影"},{"coffee","手沖咖啡"}], do: %Bonfire.Classify.Category{id: id,type: :group,profile: %{name: title},character: %{username: "!"<>id<>"@demo.local"}}
 end
 def list(filters,_) do
  q=String.downcase(Keyword.get(tl(filters),:search,""))
  %{edges: Enum.filter(groups(), &String.contains?(String.downcase(&1.profile.name <> &1.id),q)), page_info: %{}}
 end
 def get_visible(id, _), do: {:ok,Enum.find(groups(),&(&1.id == id)),:full}
 def list_topics_for_groups(_, _), do: %{}
 def group_feed_ids(g,_), do: [g.id]
end
defmodule Bonfire.Common.Types do
 def is_uid?(id), do: id in ~w(linux photo coffee)
end
defmodule Bonfire.Boundaries do
 def can?(_,_,g), do: g.id == "linux"
end
defmodule Bonfire.Federate.ActivityPub.AdapterUtils do
 def get_by_url_ap_id_or_username(_, _), do: {:error,:preview}
end
defmodule Bonfire.UI.Social.FeedLive do
 use Phoenix.LiveComponent
 @posts [
 {"linux","你用什麼方式管理家裡的 NixOS 服務？","整理了半年的設定，最近想把備份和部署流程一起簡化。","小安",128,36,240,14},
 {"photo","台北雨夜，哪個街角最適合拍倒影？","昨晚從北門一路拍到大稻埕，分享幾個雨天也能走的路線。","Mina",86,22,122,2},
 {"coffee","淺焙豆的甜感，從水溫還是研磨度開始調？","同一支豆子，降了兩度後尾韻變乾淨，想聽聽大家的做法。","阿哲",51,17,32,6},
 {"linux","小主機的低功耗實測筆記","記錄了三種待機設定的耗電差異，附上測量方法。","River",34,7,8,8},
 {"photo","週末散步攝影，這次只帶一顆定焦鏡","約在清晨六點的河濱，歡迎分享你的輕裝組合。","小晴",22,5,72,1}
 ]
 def render(assigns) do
  posts=for {id,title,body,author,likes,replies,age,bump} <- @posts, assigns.runtime_filters == nil or id in assigns.runtime_filters.feed_ids do
    g=Enum.find(Bonfire.Classify.Categories.groups(),&(&1.id == id))
    %{id: id,group: g.profile.name,title: title,body: body,author: author,likes: likes,replies: replies,age: age,bump: bump}
  end
  key=case assigns.feed_filters.sort_by do
    :date_created -> & &1.age
    :popularity_score -> & -(&1.likes+&1.replies)
    nil -> & &1.bump
  end
  assigns=assign(assigns,posts: Enum.sort_by(posts,key))
  ~H"""
  <div class="posts">
    <article :for={p <- @posts} class="post">
      <button class="vote" data-title={p.title} data-count={p.likes} aria-label={"推文 "<>p.title} aria-pressed="false">▲<b>{p.likes}</b></button>
      <div><div class="meta"><a href={"/forums/"<>p.id} data-id={p.id}>{p.group}</a>　{p.author} · {if p.age >= 60, do: "#{div(p.age,60)} 小時", else: "#{p.age} 分鐘"}前</div>
      <h2>{p.title}</h2><p>{p.body}</p><small>{p.replies} 則回覆　·　最後活動 {p.bump} 分鐘前</small></div>
    </article>
  </div>
  """
 end
end
# Keep this sample feed independent of Bonfire's database and account services.
defmodule Bonfire.Forums.Library do
 def view(_, _), do: "feed"
 def source(_), do: nil
 def change(_, _, _, _), do: :unavailable
end

defmodule Bonfire.Forums.Reading do
 def term(_), do: ""
 def page(_, _, _, _, _, _view \\ "feed"), do: {[], nil}
 def label(_), do: ""
 def url(base, sort, _, _, _, _cursor \\ nil, _view \\ "feed"), do: base <> "?sort=" <> sort
end

Code.require_file("lib/catalog.ex")
Code.require_file("lib/forums.ex")
Code.require_file("lib/web/forums_live.ex")
Code.require_file("lib/web/routes.ex")
defmodule Demo.Layout do
 use Phoenix.Component
 def root(assigns) do
 ~H"""
 <!doctype html>
 <html lang="zh-Hant"><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width, initial-scale=1"/>
 <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()}/><title>Bonfire · 論壇預覽</title>
 <link rel="stylesheet" href="/preview.css"/>
 <script defer src="/phoenix.min.js"></script><script defer src="/phoenix_live_view.min.js"></script><script defer src="/preview.js"></script>
 </head><body>
 <header><div><a href="/forums"><svg width="28" height="32" viewBox="0 0 28 32"><path fill="#ef6327" d="M13 0C18 9 7 10 6 17L3 12C-6 30 15 38 24 27Q32 18 20 8L19 15Q20 6 13 0Z"/><path fill="#ffcf64" d="M15 14C15 20 4 25 14 31Q23 27 15 14Z"/></svg>Bonfire</a><span>本機預覽 · 示範貼文與投票</span></div></header>
 {@inner_content}
 <dialog><h2>本機預覽</h2><p id="msg"></p><form method="dialog"><button>關閉</button></form></dialog>
 </body></html>
 """
 end
end
defmodule Demo.Router do
 use Phoenix.Router
 import Phoenix.LiveView.Router
 pipeline :browser do
  plug :fetch_session
  plug :protect_from_forgery
  plug :put_root_layout, html: {Demo.Layout,:root}
 end
 pipeline :user_required do
  plug :fetch_session
 end
 use Bonfire.Forums.Web.Routes
end
defmodule Demo.Endpoint do
 use Phoenix.Endpoint, otp_app: :forum_preview
 @session [store: :cookie,key: "_preview",signing_salt: "preview"]
 socket "/live",Phoenix.LiveView.Socket,websocket: [connect_info: [session: @session]]
 plug Plug.Static,at: "/",from: {:phoenix,"priv/static"},only: ["phoenix.min.js"]
 plug Plug.Static,at: "/",from: {:phoenix_live_view,"priv/static"},only: ["phoenix_live_view.min.js"]
 plug Plug.Static,at: "/",from: __DIR__,only: ["preview.css","preview.js"]
 plug Plug.Session,@session
 plug Plug.Parsers,parsers: [:urlencoded]
 plug Demo.Router
end
{:ok,_}=Supervisor.start_link([{Phoenix.PubSub,name: Demo.PubSub},Demo.Endpoint],strategy: :one_for_one)
Process.sleep(:infinity)
