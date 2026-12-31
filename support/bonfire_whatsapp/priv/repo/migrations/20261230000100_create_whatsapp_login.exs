defmodule Bonfire.WhatsApp.CreateLogin do
  use Ecto.Migration

  def change do
    create table(:whatsapp_binding, primary_key: false) do
      add :subject, :string, primary_key: true
      # Bonfire's account view projects active rows from Needle's pointer table.
      add :account_id, references(:pointers_pointer, type: :uuid, on_delete: :delete_all), null: false
    end

    create unique_index(:whatsapp_binding, [:account_id])

    create table(:whatsapp_challenge, primary_key: false) do
      add :id, :string, primary_key: true
      add :stage, :string, null: false
      add :subject, :string
      add :proof, :binary
      add :attempts, :integer, null: false, default: 0
      add :email, :string
      add :username, :string
      add :expires_at, :utc_datetime, null: false
    end

    create index(:whatsapp_challenge, [:expires_at])
  end
end
