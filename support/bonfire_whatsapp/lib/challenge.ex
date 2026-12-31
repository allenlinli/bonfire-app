defmodule Bonfire.WhatsApp.Challenge do
  use Ecto.Schema

  @primary_key {:id, :string, autogenerate: false}
  schema "whatsapp_challenge" do
    # Legacy :otp and :failed rows remain readable until the cleanup job removes them.
    field :stage, Ecto.Enum, values: [:waiting, :received, :profile, :email, :device, :link, :unavailable, :otp, :failed]
    field :subject, :string
    field :proof, :binary, redact: true
    field :email, :string, redact: true
    field :username, :string
    field :expires_at, :utc_datetime
  end
end
