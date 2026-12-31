defmodule Bonfire.Forums.Web.ForumsLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  @guest_allowed_events ~w(catalog local-next)
  alias Bonfire.Forums
  alias Bonfire.Forums.Catalog

  declare_extension(l("Forums"),
    icon: "ph:chats",
    description: l("Explore federated discussions"),
    default_nav: [__MODULE__]
  )

  declare_nav_link(l("Forums"), page: "forums", href: "/forums", icon: "ph:chats")
  on_mount({LivePlugs, [Bonfire.UI.Me.LivePlugs.LoadCurrentUser]})

  data(signed_in, :boolean)
  data(group, :any)
  data(moderator, :boolean)
  data(sort, :string)
  data(base, :string)
  data(filters, :map)
  data(scope, :any)
  data(groups, :list)
  data(cursor, :any)
  data(term, :string)
  data(remote, :any)
  data(next, :any)
  data(busy, :boolean)
  data(problem, :string)

  def mount(params, _, socket) do
    sort = Forums.sort(params["sort"])

    socket =
      assign(socket,
        page: "forums",
        signed_in: not is_nil(current_user(socket)),
        page_title: l("Forums"),
        group: nil,
        moderator: false,
        base: "/forums",
        sort: sort,
        filters: Forums.filters(sort),
        scope: nil,
        groups: [],
        term: "",
        cursor: nil,
        remote: nil,
        next: nil,
        busy: false,
        problem: nil
      )

    case socket.assigns.live_action do
      :explore ->
        term =
          case params["q"] do
            q when is_binary(q) -> q |> String.trim() |> String.slice(0, 120)
            _ -> ""
          end

        {:ok, local_page(assign(socket, term: term), nil)}

      :forum ->
        user = current_user(socket)

        case Forums.open(user, params["id"]) do
          {:ok, group, :preview} ->
            {:ok, Phoenix.LiveView.redirect(socket, to: "/group/#{group.id}")}

          {:ok, group, :full} ->
            {:ok,
             assign(socket,
               group: group,
               base: "/forums/#{group.id}",
               page_title: Forums.title(group),
               scope: Forums.scope(user, group),
               moderator: Bonfire.Boundaries.can?(user, :mediate, group) == true
             )}

          _ ->
            {:ok, Phoenix.LiveView.redirect(socket, to: "/forums/explore")}
        end

      :feed ->
        {:ok, socket}
    end
  end

  defp local_page(socket, cursor) do
    {groups, next} = Forums.discover(current_user(socket), socket.assigns.term, cursor)
    assign(socket, groups: groups, cursor: next)
  end

  def handle_event("local-next", _, socket) do
    {:noreply, local_page(socket, socket.assigns.cursor)}
  end

  def handle_event(action, _, %{assigns: %{busy: true}} = socket)
      when action in ["catalog", "resolve"], do: {:noreply, socket}

  def handle_event("catalog", _, %{assigns: %{live_action: :explore}} = socket) do
    %{term: term, next: cursor} = socket.assigns

    {:noreply,
     socket
     |> assign(busy: true, problem: nil)
     |> Phoenix.LiveView.start_async(:catalog, fn -> Catalog.fetch(term, cursor) end)}
  end

  def handle_event("resolve", %{"uri" => uri}, socket) do
    if socket.assigns[:signed_in] == true and Catalog.enabled?() and
         Enum.any?(socket.assigns.remote || [], &(&1.uri == uri)) do
      user = current_user(socket)

      {:noreply,
       socket
       |> assign(busy: true, problem: nil)
       |> Phoenix.LiveView.start_async(:resolve, fn -> Forums.resolve(user, uri) end)}
    else
      {:noreply, socket}
    end
  end

  def handle_async(:catalog, {:ok, {:ok, rows, cursor}}, socket) do
    {:noreply, assign(socket, remote: rows, next: cursor, busy: false)}
  end

  def handle_async(:resolve, {:ok, {:ok, id}}, socket) do
    {:noreply, Phoenix.LiveView.redirect(socket, to: "/forums/#{id}")}
  end

  def handle_async(:resolve, _, socket) do
    {:noreply,
     assign(socket, busy: false, problem: l("This group is unavailable or restricted."))}
  end

  def handle_async(:catalog, _, socket) do
    {:noreply, assign(socket, busy: false, problem: l("Catalog unavailable. Please try again."))}
  end
end
