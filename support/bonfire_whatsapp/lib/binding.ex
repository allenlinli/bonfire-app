defmodule Bonfire.WhatsApp.Binding do
  use Ecto.Schema

  @primary_key {:subject, :string, autogenerate: false}
  schema "whatsapp_binding" do
    field :account_id, Needle.UID
  end
end
