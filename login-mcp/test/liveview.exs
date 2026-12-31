# Standalone test app. No Bonfire data, vault access, or database.
if Code.ensure_loaded?(Phoenix.Endpoint) do
  for app <- [:bandit, :phoenix, :phoenix_live_view, :jason], do: Application.ensure_all_started(app)
else
  Mix.install([{:phoenix, "1.8.19"}, {:phoenix_live_view, "1.2.18"},
    {:bandit, "1.16.0"}, {:jason, "~> 1.4"}])
end
Logger.configure(level: :error)
Application.put_env(:demo_login, Demo.Endpoint,
  adapter: Bandit.PhoenixAdapter, http: [ip: {127,0,0,1}, port: 0],
  secret_key_base: Base.encode64(:crypto.strong_rand_bytes(64)),
  live_view: [signing_salt: "local-mcp"], pubsub_server: Demo.PubSub,
  url: [host: "127.0.0.1"], server: true)

defmodule Demo.Page do
  use Phoenix.Controller, formats: [:html]
  def login(conn, _) do
    html(conn, """
    <form id="login-form" action="/login" method="post">
    <input type="hidden" name="_csrf_token" value="#{Plug.CSRFProtection.get_csrf_token()}">
    <input name="login_fields[email_or_username]">
    <input name="login_fields[password]" type="password"></form>
    """)
  end
  def submit(conn, %{"login_fields" => %{"email_or_username" => "test", "password" => "fake-only"}}) do
    conn |> put_session(:signed_in, true) |> put_status(303) |> redirect(to: "/switch-user")
  end
  def home(conn, _) do
    if get_session(conn,:signed_in), do: html(conn,"<main id='switch-user'>Ready</main>"),
      else: send_resp(conn,403,"Sign in")
  end
end

defmodule Demo.Counter do
  use Phoenix.LiveView
  def mount(_params, %{"signed_in" => true}, socket) do
    {:ok, assign(socket, count: 0, name: "", csrf: Plug.CSRFProtection.get_csrf_token())}
  end
  def render(assigns) do
    ~H"""
    <main>
      <meta name="csrf-token" content={@csrf}/>
      <button id="up" phx-click="up">Increment</button><span id="value">Count {@count}</span>
      <form phx-submit="save"><input name="name" id="name"/></form>
      <p>Hello {@name}</p>
      <script src="/phoenix.js"></script>
      <script src="/phoenix_live_view.js"></script>
      <script>
        const csrf = document.querySelector('meta[name=csrf-token]').content;
        window.liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {params: {_csrf_token: csrf}});
        window.liveSocket.connect();
      </script>
    </main>
    """
  end
  def handle_event("up", _, socket), do: {:noreply, update(socket, :count, &(&1+1))}
  def handle_event("save", %{"name" => name}, socket), do: {:noreply, assign(socket, name: name)}
end

defmodule Demo.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router
  pipeline :browser do
    plug :fetch_session
    plug :protect_from_forgery
  end
  scope "/" do
    pipe_through :browser
    get "/login", Demo.Page, :login
    post "/login", Demo.Page, :submit
    get "/switch-user", Demo.Page, :home
    live "/feed/local", Demo.Counter
  end
end

defmodule Demo.Endpoint do
  use Phoenix.Endpoint, otp_app: :demo_login
  @session [store: :cookie, key: "demo_local", signing_salt: "demo-test"]
  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]]
  plug Plug.Static, at: "/", from: :phoenix, only: ["phoenix.js"]
  plug Plug.Static, at: "/", from: :phoenix_live_view, only: ["phoenix_live_view.js"]
  plug Plug.Session, @session
  plug Plug.Parsers, parsers: [:urlencoded]
  plug Demo.Router
end
{:ok, _} = Supervisor.start_link([{Phoenix.PubSub, name: Demo.PubSub}, Demo.Endpoint], strategy: :one_for_one)
{:ok, {_,port}} = Demo.Endpoint.server_info(:http)
IO.puts("READY #{port}")
IO.read(:stdio, :line)
