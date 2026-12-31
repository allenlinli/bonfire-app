# Only for an isolated Bonfire test instance. No provider credentials or deliveries.
defmodule Bonfire.WhatsApp.CheckDelivery do
  def email(_, url) do
    Process.put(:test_link, url)
    :ok
  end
end

defmodule Bonfire.WhatsApp.Check do
  alias Bonfire.Common.Repo
  alias Bonfire.Me.{Accounts, Users}
  alias Bonfire.WhatsApp.{Flow, Binding, Challenge, Webhook, Delivery}
  import Ecto.Query

  def run do
    true = System.get_env("WA_ACCESS_TOKEN") == "local_only"
    false = Accounts.is_first_account?()
    false = Accounts.instance_is_invite_only?()
    previous = Application.get_env(:bonfire_whatsapp, :delivery, Delivery)
    Application.put_env(:bonfire_whatsapp, :delivery, Bonfire.WhatsApp.CheckDelivery)
    try do
      run_checks()
    after
      Application.put_env(:bonfire_whatsapp, :delivery, previous)
    end
  end

  defp run_checks do
    {:error, :finished} = Repo.transaction(fn ->
      check_callback()
      check_expiry()
      check_link()
      check_signup()
      Repo.rollback(:finished)
    end)
    check_rollback()
    IO.puts("PASS all database checks (rolled back)")
  end

  defp check_callback do
    token = System.fetch_env!("WA_VERIFY_TOKEN")
    {:ok, "123"} = Webhook.verify(%{"hub.mode" => "subscribe", "hub.verify_token" => token, "hub.challenge" => "123"})
    :error = Webhook.verify(%{"hub.mode" => "subscribe", "hub.verify_token" => "wrong", "hub.challenge" => "123"})
    :error = Webhook.receive_body("{}", [])
    :error = Webhook.receive_body(nil, ["sha256=bad"])
    :received = contact_event(nil, "595981000000")
    :unavailable = contact_event(nil, "595981000001")
    :unavailable = contact_event(unique(), "595981000000")
    IO.puts("PASS signed contact fallback, mismatched senders and conflicting IDs")
    secret = Flow.start(nil)
    :ok = Flow.inbound(Flow.current(secret).id, unique())
    %{stage: :received} = Flow.current(secret)
    secret = Flow.start(secret)
    Flow.inbound(Flow.current(secret).id, nil)
    %{stage: :unavailable} = Flow.current(secret)
    IO.puts("PASS webhook handshake, BSUID-only verification, no fallback to phone or username")
  end

  defp contact_event(sender_id, contact_phone) do
    secret = Flow.start(nil)
    message = %{type: "text", text: %{body: Webhook.message(Flow.current(secret).id)},
                from: "595981000000", from_user_id: sender_id}
    value = %{messaging_product: "whatsapp", messages: [message],
              metadata: %{phone_number_id: System.fetch_env!("WA_PHONE_NUMBER_ID")},
              contacts: [%{wa_id: contact_phone, user_id: unique()}]}
    body = Jason.encode!(%{object: "whatsapp_business_account",
                           entry: [%{changes: [%{field: "messages", value: value}]}]})
    signature = :crypto.mac(:hmac, :sha256, System.fetch_env!("WA_APP_SECRET"), body)
    :ok = Webhook.receive_body(body, ["sha256=" <> Base.encode16(signature, case: :lower)])
    Flow.current(secret).stage
  end

  defp check_expiry do
    secret = begin_login(unique())
    id = Flow.current(secret).id
    Repo.update_all(from(c in Challenge, where: c.id == ^id), set: [expires_at: ~U[2000-01-01 00:00:00Z]])
    {:error, :expired} = Flow.verify(secret, nil)
    Flow.purge()
    nil = Repo.get(Challenge, id)
    secret = begin_login(unique())
    {:error, :wrong_stage} = Flow.inbound(Flow.current(secret).id, unique())
    :ok = Flow.verify(secret, nil)
    {:error, :wrong_stage} = Flow.verify(secret, nil)
    IO.puts("PASS expiry, pruning and single-use message")
  end

  defp check_link do
    address = unique() <> "@example.org"
    {:ok, account} = Accounts.signup(%{email: %{email_address: address}}, passwordless: true, must_confirm?: false)
    subject = unique()
    secret = begin_login(subject)
    :ok = Flow.verify(secret, nil)
    token = mail(secret, address, unique())
    :ok = Flow.confirm(secret, token, nil)
    nil = Repo.get_by(Binding, account_id: account.id)
    {:error, :native_login} = Flow.link(secret, nil)
    {:error, :native_login} = Flow.link(secret, "different")
    :linked = Flow.link(secret, account.id)
    {:error, :expired} = Flow.link(secret, account.id)
    secret = begin_login(subject)
    :ok = Flow.verify(secret, nil)
    %{stage: :device} = Flow.current(secret)
    {:error, :wrong_stage} = Flow.profile(secret, "other@example.org", unique())
    {:error, :expired} = Flow.confirm(secret, "invalid", nil)
    {:login, returned, nil} = Flow.confirm(secret, email_token(), nil)
    secret = begin_login(subject)
    trusted = %{"account" => account.id, "issued" => System.system_time(:millisecond)}
    {:login, ^returned, nil} = Flow.verify(secret, trusted)
    {:error, :expired} = Flow.verify(secret, trusted)
    secret = begin_login(subject)
    :ok = Flow.verify(secret, %{trusted | "issued" => 0})
    %{stage: :device} = Flow.current(secret)
    IO.puts("PASS remembered and unrecognized browsers, replay and expiry")
    true = returned.id == account.id
    IO.puts("PASS existing email, explicit owner-only link, replay and no-profile login")
  end

  defp check_signup do
    address = unique() <> "@example.org"
    name = unique()
    subject = unique()
    secret = begin_login(subject)
    :ok = Flow.verify(secret, nil)
    {:error, :invalid_profile} = Flow.profile(secret, "bad", name)
    old = mail(secret, address, name)
    current = mail(secret, address, name)
    {:error, :expired} = Flow.confirm(secret, old, nil)
    nil = Accounts.get_by_email(address)
    {:login, account, user} = Flow.confirm(secret, current, nil)
    true = account.email.confirmed_at != nil
    false = Accounts.account_has_password?(account)
    true = Users.get_current(user.id) != nil
    {:error, :expired} = Flow.confirm(secret, current, nil)
    IO.puts("PASS no account before confirmation, resend, verified passwordless account")
  end

  defp check_rollback do
    address = unique() <> "@example.org"
    secret = begin_login(unique())
    :ok = Flow.verify(secret, nil)
    token = mail(secret, address, System.get_env("WA_TEST_EXISTING_USER", "localadmin"))
    {:error, :registration} = Flow.confirm(secret, token, nil)
    nil = Accounts.get_by_email(address)
    challenge = Flow.current(secret)
    nil = Repo.get(Binding, challenge.subject)
    Repo.delete!(challenge)
    IO.puts("PASS duplicate username rolls back both account and binding")
  end

  defp begin_login(subject) do
    secret = Flow.start(nil)
    :ok = Flow.inbound(Flow.current(secret).id, subject)
    secret
  end

  defp mail(secret, address, name) do
    :ok = Flow.profile(secret, address, name)
    email_token()
  end

  defp email_token do
    Process.delete(:test_link) |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query() |> Map.fetch!("token")
  end

  defp unique, do: "wa" <> Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)
end

Bonfire.WhatsApp.Check.run()
