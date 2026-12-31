defmodule Bonfire.PhotoWall.Web.PhotoWallLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  alias Bonfire.PhotoWall
  alias Bonfire.PhotoWall.Stock

  declare_extension(l("照片牆"),
    icon: "ph:grid-nine",
    description: l("用照片瀏覽貼文"),
    default_nav: [__MODULE__]
  )

  declare_nav_link(l("照片牆"), page: "photos", href: "/photos", icon: "ph:grid-nine")
  on_mount({LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]})

  data(tiles, :list)
  data(feed, :atom)
  data(cursor, :any)
  data(history, :list)
  data(error, :boolean)
  data(wall_mode, :string)
  data(stock, :map)
  data(stock_state, :atom)

  @external_resource Path.expand("wall.css", __DIR__)
  @css File.read!(Path.expand("wall.css", __DIR__))
  def css, do: Phoenix.HTML.raw(["<style>", @css, "</style>"])

  def mount(params, _, socket) do
    feed =
      case params["feed"] do
        "following" -> :my
        "articles" -> :articles
        _ -> :explore
      end

    socket =
      assign(socket,
        page: "photos",
        page_title: l("照片牆"),
        tiles: [],
        feed: feed,
        cursor: nil,
        history: [],
        error: false,
        wall_mode: "grid",
        stock: %{},
        stock_state: :off
      )

    socket =
      if Phoenix.LiveView.connected?(socket) and Stock.enabled?() do
        socket
        |> assign(stock_state: :loading)
        |> Phoenix.LiveView.start_async(:stock, &Stock.catalogue/0)
      else
        socket
      end

    socket =
      Phoenix.LiveView.attach_hook(socket, :wall_replies, :handle_info, &handle_wall_info/2)

    {:ok, load_page(socket, [nil])}
  end

  defp handle_wall_info({{Bonfire.Social.Threads.LiveHandler, :new_reply}, {id, _}}, socket) do
    if Enum.any?(socket.assigns.tiles, &(&1.id == id)) and
         socket.assigns[:wall_refresh_pending] != true do
      Process.send_after(self(), :refresh_photo_wall, 350)
      {:halt, assign(socket, wall_refresh_pending: true)}
    else
      {:cont, socket}
    end
  end

  defp handle_wall_info(:refresh_photo_wall, socket) do
    updated = load_page(socket, socket.assigns.history)
    {:halt, assign(updated, wall_refresh_pending: false)}
  end

  defp handle_wall_info(_, socket), do: {:cont, socket}

  defp update_topics(socket, tiles) do
    if Phoenix.LiveView.connected?(socket) do
      old = Enum.map(socket.assigns.tiles, & &1.id)
      new = Enum.map(tiles, & &1.id)
      Bonfire.Common.PubSub.unsubscribe(old -- new)
      Bonfire.Common.PubSub.subscribe(new -- old, socket)
    end
  end

  defp load_page(socket, [cursor | _] = history) do
    case PhotoWall.page(current_user(socket), socket.assigns.feed, cursor) do
      {:ok, tiles, next} ->
        update_topics(socket, tiles)
        assign(socket, tiles: tiles, history: history, cursor: next, error: false)

      :error ->
        assign(socket, error: true)
    end
  end

  def handle_async(:stock, {:ok, photos}, socket) when is_map(photos) and map_size(photos) > 0,
    do: {:noreply, assign(socket, stock: photos, stock_state: :ready)}

  def handle_async(:stock, _, socket), do: {:noreply, assign(socket, stock_state: :off)}

  def handle_event("layout", %{"mode" => mode}, socket) when mode in ["grid", "stream"],
    do: {:noreply, assign(socket, wall_mode: mode)}

  def handle_event("next", _, %{assigns: %{cursor: next, history: history}} = socket)
      when not is_nil(next),
      do: {:noreply, load_page(socket, [next | history])}

  def handle_event("prev", _, %{assigns: %{history: [_current, previous | rest]}} = socket),
    do: {:noreply, load_page(socket, [previous | rest])}

  def handle_event(_, _, socket), do: {:noreply, socket}
end
