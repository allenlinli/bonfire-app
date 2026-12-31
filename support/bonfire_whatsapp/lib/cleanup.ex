defmodule Bonfire.WhatsApp.Cleanup do
  @moduledoc "Periodically erase abandoned flows, even on a quiet instance."
  use GenServer

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil)

  @impl true
  def init(nil) do
    schedule()
    {:ok, nil}
  end

  @impl true
  def handle_info(:purge, nil) do
    Bonfire.WhatsApp.Flow.purge()
    schedule()
    {:noreply, nil}
  end

  defp schedule do
    Process.send_after(self(), :purge, :timer.minutes(5))
  end
end
