defmodule Bonfire.WhatsApp.Web.AuthController do
  use Phoenix.Controller, formats: [:html]
  alias Bonfire.WhatsApp.{Delivery, Flow, Web.Page}
  alias Bonfire.UI.Me.{CreateUserViewLive, LoginController}

  @path "/auth/whatsapp"
  @cookie "bonfire_wa_flow"
  @device "bonfire_wa_device"
  @trust_seconds 30 * 24 * 60 * 60
  plug :prepare
  plug Bonfire.UI.Me.Plugs.LoadCurrentUser

  defp prepare(conn, _) do
    conn = conn |> put_resp_header("cache-control", "no-store") |> put_resp_header("referrer-policy", "no-referrer")

    if Delivery.configured?() do
      fetch_cookies(conn, signed: [@cookie], encrypted: [@device])
    else
      conn |> put_status(503) |> text("WhatsApp no está disponible. Usa /login.") |> halt()
    end
  end

  @doc "GET never redeems either proof, including when a mail scanner opens a link."
  def show(conn, params), do: render_page(conn, params["token"], nil)

  @doc "Polling is read-only. Never disclose a WhatsApp identifier or a member's email."
  def status(conn, _) do
    case Flow.current(conn.cookies[@cookie]) do
      nil -> json(conn, %{stage: :expired})
      challenge -> json(conn, %{stage: challenge.stage, ref: challenge.id})
    end
  end

  @doc "Only the originating browser may advance a live challenge."
  def advance(conn, %{"step" => step}) when step in ~w(start verify profile confirm link cancel) do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()
    limit = if step == "start", do: 8, else: 30

    case Bonfire.UI.Common.RateLimit.check(:whatsapp_forms, step <> ":" <> ip, 60_000, limit) do
      :ok -> dispatch(conn, step, conn.body_params, conn.cookies[@cookie], get_session(conn, :current_account_id))
      _ -> render_page(put_status(conn, 429), nil, :limit)
    end
  end

  def advance(conn, _), do: send_resp(conn, 404, "")

  defp dispatch(conn, "start", _, previous, nil) do
    secret = Flow.start(previous)

    conn
    |> put_resp_cookie(@cookie, secret, sign: true, http_only: true, same_site: "Lax",
      secure: String.starts_with?(Bonfire.Common.URIs.base_url(), "https://"), path: @path, max_age: 3600)
    |> redirect(to: @path)
  end

  defp dispatch(conn, "cancel", _, secret, nil) do
    Flow.cancel(secret)
    redirect(clear(conn), to: @path)
  end

  defp dispatch(conn, _, _, nil, _), do: finish(conn, {:error, :expired})

  defp dispatch(conn, "verify", %{"ref" => ref}, secret, nil) when is_binary(ref) do
    case Flow.current(secret) do
      %{id: ^ref} -> finish(conn, Flow.verify(secret, conn.cookies[@device]))
      _ -> finish(conn, {:error, :expired})
    end
  end

  defp dispatch(conn, "profile", %{"email" => email, "username" => name, "conduct" => "yes"} = params, secret, nil)
       when is_binary(email) and is_binary(name) do
    if not CreateUserViewLive.extra_consent_enabled?() or params["extra"] == "yes" do
      finish(conn, Flow.profile(secret, email, name))
    else
      finish(conn, {:error, :invalid_profile})
    end
  end

  defp dispatch(conn, "confirm", %{"token" => token}, secret, nil) when is_binary(token),
    do: confirm(conn, secret, token)

  defp dispatch(conn, "link", %{"accept" => "yes"}, secret, account_id) when is_binary(account_id),
    do: finish(conn, Flow.link(secret, account_id))

  defp dispatch(conn, _, _, _, _), do: finish(conn, {:error, :wrong_stage})

  defp confirm(conn, secret, token) do
    case Flow.confirm(secret, token, get_session(conn, :invite)) do
      {:login, account, _} = result -> finish(remember(conn, account.id), result)
      other -> finish(conn, other)
    end
  end

  defp remember(conn, account_id) do
    device = %{"account" => account_id, "issued" => System.system_time(:millisecond)}
    put_resp_cookie(conn, @device, device, encrypt: true, http_only: true, same_site: "Lax",
      secure: String.starts_with?(Bonfire.Common.URIs.base_url(), "https://"),
      path: @path, max_age: @trust_seconds)
  end

  defp finish(conn, {:login, account, user}),
    do: LoginController.logged_in(account, user, clear(conn), %{}, nil)

  defp finish(conn, :linked) do
    conn |> remember(get_session(conn, :current_account_id)) |> clear() |> redirect(to: "/")
  end
  defp finish(conn, :ok), do: redirect(conn, to: @path)
  defp finish(conn, {:error, reason}), do: render_page(put_status(conn, 422), nil, reason)
  defp clear(conn), do: delete_resp_cookie(conn, @cookie, path: @path)

  defp render_page(conn, token, error) do
    challenge = Flow.current(conn.cookies[@cookie])
    signed_in = is_binary(get_session(conn, :current_account_id))

    stage =
      cond do
        challenge && challenge.stage == :link -> :link
        signed_in -> :signed_in
        is_binary(token) and match?(%{stage: :device}, challenge) -> :confirm_device
        is_binary(token) and match?(%{stage: :email}, challenge) -> :confirm
        match?(%{stage: old} when old in [:otp, :failed], challenge) -> :expired
        is_binary(token) -> :expired
        challenge -> challenge.stage
        conn.cookies[@cookie] -> :expired
        true -> :start
      end

    page = Page.render(%{
      stage: stage, challenge: challenge, token: token, error: error, signed_in: signed_in,
      extra: CreateUserViewLive.extra_consent_text(), app: Bonfire.Mailer.app_name(),
      link: whatsapp_link(challenge), form: Phoenix.Component.to_form(%{})
    })

    html(conn, Phoenix.HTML.Safe.to_iodata(page))
  end
  defp whatsapp_link(%{stage: :waiting, id: ref}) do
    message = Bonfire.WhatsApp.Webhook.message(ref)
    "https://wa.me/" <> System.fetch_env!("WA_BUSINESS_NUMBER") <> "?text=" <> URI.encode_www_form(message)
  end

  defp whatsapp_link(_), do: nil
end
