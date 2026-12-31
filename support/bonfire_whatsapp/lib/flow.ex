defmodule Bonfire.WhatsApp.Flow do
  @moduledoc "One browser, one WhatsApp challenge, one eventual login. Lock each transition in PostgreSQL."
  import Ecto.Query, only: [from: 2]
  alias Bonfire.Common.Repo
  alias Bonfire.WhatsApp.{Challenge, Delivery, Identity}
  alias Bonfire.UI.Common.RateLimit
  alias Bonfire.Me.Accounts

  @doc "Start with an opaque browser secret. Only its digest goes into the public wa.me link."
  def start(previous) do
    cancel(previous)
    secret = random()
    Repo.insert!(%Challenge{id: digest(secret), stage: :waiting, expires_at: expires(300)})
    secret
  end

  @doc "Invalidate any pending proof when leaving or restarting the flow."
  def cancel(nil), do: :ok
  def cancel(secret), do: Repo.delete_all(from c in Challenge, where: c.id == ^digest(secret))

  @doc "Remove expired challenges, including abandoned signups."
  def purge do
    Repo.delete_all(from c in Challenge, where: c.expires_at <= ^now())
  end

  @doc "Look up an unexpired challenge in its originating browser."
  def current(nil), do: nil
  def current(secret), do: Repo.one(active(digest(secret)))

  @doc "A signed message verifies the WhatsApp sender. Only the original browser can continue."
  def inbound(ref, bsuid) do
    locked(ref, [:waiting], fn challenge ->
      if is_binary(bsuid) and byte_size(bsuid) in 4..160 do
        subject = digest(System.fetch_env!("WA_BUSINESS_ID") <> ":" <> bsuid)
        update(challenge, stage: :received, subject: subject)
      else
        update(challenge, stage: :unavailable)
      end

      :ok
    end)
  end

  @doc "Finish a received message once. A forwarded wa.me link cannot authorize a new browser."
  def verify(secret, device) do
    locked(digest(secret), [:received], fn challenge ->
      case Identity.resolve(challenge.subject) do
        :new ->
          update(challenge, stage: :profile, expires_at: expires(900))
          :ok

        {:login, account, _} = result ->
          if trusted?(device, account.id) do
            Repo.delete!(challenge)
            result
          else
            request_device_confirmation(challenge, account.email.email_address)
          end

        error ->
          Repo.delete!(challenge)
          error
      end
    end)
    |> deliver_if_requested()
  end

  defp trusted?(%{"account" => id, "issued" => issued}, id) when is_integer(issued) do
    age = System.system_time(:millisecond) - issued
    age in 0..2_592_000_000 and not Accounts.session_revoked?(Accounts.get_current(id), issued)
  end

  defp trusted?(_, _), do: false

  defp request_device_confirmation(challenge, address) do
    if RateLimit.check(:whatsapp_device, challenge.subject, 600_000, 3) == :ok and
         Accounts.within_email_cap?(address) do
      request_email(challenge, :device, address, nil)
    else
      {:error, :limit}
    end
  end

  @doc "Send a fresh, single-use confirmation. A resend invalidates the earlier link."
  def profile(secret, email, username) when is_binary(email) and is_binary(username) do
    address = String.trim(email) |> String.downcase()
    username = username |> String.trim() |> String.trim_leading("@")
    if valid?(address, username) do
      locked(digest(secret), [:profile, :email], fn challenge ->
        if Accounts.within_email_cap?(address),
          do: request_email(challenge, :email, address, username),
          else: {:error, :limit}
      end)
      |> deliver_if_requested()
    else
      {:error, :invalid_profile}
    end
  end

  defp request_email(challenge, stage, address, username) do
    token = random()
    update(challenge, stage: stage, email: address, username: username,
      proof: :crypto.hash(:sha256, token), expires_at: expires(900))
    {:send, address, token}
  end

  defp deliver_if_requested({:send, address, token}) do
    url = Bonfire.Common.URIs.base_url() <> "/auth/whatsapp/confirm?token=" <> token
    if delivery().email(address, url) == :ok, do: :ok, else: {:error, :delivery}
  end

  defp deliver_if_requested(result), do: result

  defp valid?(email, username) do
    changeset =
      Ecto.Changeset.cast({%{}, %{email: :string, username: :string}},
        %{email: email, username: username}, [:email, :username])
      |> Ecto.Changeset.validate_required([:email, :username])
      |> Ecto.Changeset.validate_length(:email, max: 254)
      |> Ecto.Changeset.validate_format(:email, ~r/\A[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+\z/)
      |> Ecto.Changeset.validate_format(:username, ~r/\A[a-zA-Z0-9_]{3,30}\z/)

    changeset.valid?
  end

  @doc "Only the form POST may redeem an email link. Roll back the whole signup on any failure."
  def confirm(secret, token, invite) when is_binary(token) do
    locked(digest(secret), [:email, :device], fn challenge ->
      if Plug.Crypto.secure_compare(challenge.proof, :crypto.hash(:sha256, token)) do
        case complete(challenge, invite) do
          :existing ->
            update(challenge, stage: :link, proof: nil)
            :ok

          {:login, _, _} = login ->
            Repo.delete!(challenge)
            login

          {:error, reason} ->
            Repo.rollback(reason)
        end
      else
        {:error, :expired}
      end
    end)
  end

  defp complete(%{stage: :device, email: address, subject: subject}, _) do
    case Identity.resolve(subject) do
      {:login, %{email: %{email_address: ^address}}, _} = result -> result
      _ -> {:error, :native_login}
    end
  end

  defp complete(challenge, invite), do: Identity.register(challenge, invite)

  @doc "A separate, explicit confirmation after native login is required for an existing address."
  def link(secret, account_id) do
    locked(digest(secret), [:link], fn challenge ->
      with :ok <- Identity.link(challenge, account_id) do
        Repo.delete!(challenge)
        :linked
      end
    end)
  end

  defp locked(id, stages, fun) do
    case Repo.transaction(fn ->
           case Repo.one(from c in active(id), lock: "FOR UPDATE") do
             %{stage: stage} = challenge when not is_nil(stage) ->
               if stage in stages, do: fun.(challenge), else: {:error, :wrong_stage}

             nil -> {:error, :expired}
           end
         end) do
      {:ok, result} -> result
      {:error, reason} -> {:error, reason}
    end
  end

  defp active(id), do: from(c in Challenge, where: c.id == ^id and c.expires_at > ^now())
  defp update(challenge, changes), do: Repo.update!(Ecto.Changeset.change(challenge, changes))
  defp now, do: DateTime.utc_now(:second)
  defp expires(seconds), do: DateTime.add(now(), seconds, :second)
  defp random, do: Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
  defp digest(value), do: Base.url_encode64(:crypto.hash(:sha256, value), padding: false)
  defp delivery, do: Application.get_env(:bonfire_whatsapp, :delivery, Delivery)
end
