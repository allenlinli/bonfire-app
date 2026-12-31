defmodule Bonfire.WhatsApp.Application do
  use Application

  @impl true
  def start(_type, _args) do
    jobs = if Bonfire.WhatsApp.Delivery.configured?(), do: [Bonfire.WhatsApp.Cleanup], else: []
    Supervisor.start_link(jobs, strategy: :one_for_one)
  end
end
