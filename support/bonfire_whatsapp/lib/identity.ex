defmodule Bonfire.WhatsApp.Identity do
  @moduledoc "Bridge a verified WhatsApp subject to a private Bonfire account."
  alias Bonfire.Me.{Accounts, Users}
  alias Bonfire.WhatsApp.Binding
  alias Bonfire.Common.Repo

  @doc "Resolve a returning member using the usual account and profile checks."
  def resolve(subject) do
    case Repo.get(Binding, subject) do
      nil -> :new
      binding -> login(binding.account_id)
    end
  end

  defp login(id) do
    with %{email: %{confirmed_at: confirmed}} = account when not is_nil(confirmed) <-
           Repo.one(Accounts.Queries.login_by_account_id(id)),
         {:ok, _} <- Accounts.SecondFactors.maybe_authenticate(account, %{}) do
      Users.by_account!(account)

      user =
        case Users.get_only_in_account(account) do
          {:ok, only} -> Users.check_active!(only)
          _ -> nil
        end

      {:login, account, user}
    else
      _ -> {:error, :native_login}
    end
  end

  @doc "Create only after inbox verification. An existing email must go through native login."
  def register(challenge, invite) do
    if Accounts.get_by_email(challenge.email) do
      :existing
    else
      create(challenge, invite)
    end
  end

  defp create(%{email: email, username: username, subject: subject}, invite) do
    opts = [passwordless: true, must_confirm?: false, invite: invite, is_first_account?: false]
    params = %{character: %{username: username}, profile: %{name: username}}

    with false <- Accounts.is_first_account?() or Users.is_first_user?(),
         {:ok, account} <- Accounts.signup(%{email: %{email_address: email}}, opts),
         {:ok, account} <- ensure_confirmed(account),
         :ok <- bind(subject, account.id),
         %Ecto.Changeset{} = changeset <- Users.changeset(:create, params, account),
         {:ok, user} <- Users.create(changeset, make_admin?: false) do
      {:login, account, user}
    else
      {:error, :conflict} -> {:error, :conflict}
      _ -> {:error, :registration}
    end
  end

  defp ensure_confirmed(%{email: %{confirmed_at: nil}} = account), do: Accounts.confirm_email(account)
  defp ensure_confirmed(account), do: {:ok, account}

  @doc "Only the signed-in owner of the verified address may opt in to a binding."
  def link(challenge, account_id) do
    case Accounts.get_by_email(challenge.email) do
      %{id: ^account_id, email: %{confirmed_at: confirmed}} when not is_nil(confirmed) ->
        bind(challenge.subject, account_id)

      _ ->
        {:error, :native_login}
    end
  end

  defp bind(subject, account_id) do
    case Repo.insert_all(Binding, [%{subject: subject, account_id: account_id}], on_conflict: :nothing) do
      {1, _} -> :ok
      {0, _} -> {:error, :conflict}
    end
  end
end
