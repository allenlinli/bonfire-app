defmodule Bonfire.Forums.Web.ForumsLive do
  use Bonfire.UI.Common.Web, :surface_live_view
  @guest_allowed_events ~w(catalog local-next)
  alias Bonfire.Forums
  alias Bonfire.Forums.{Catalog, Reading, Library}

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

  data(view, :string)
  data(joined, :boolean)
  data(unread, :boolean)
  data(rows, :any)
  data(before_id, :any)

  def mount(params, _, socket) do
    sort = Forums.sort(params["sort"])
    signed_in = not is_nil(current_user(socket))
    default_view = if signed_in and !params["sort"], do: "list", else: "feed"

    socket =
      assign(socket,
        page: "forums",
        signed_in: signed_in,
        view: Library.view(params["view"] || default_view, signed_in),
        page_title: l("Forums"),
        group: nil,
        moderator: false,
        base: "/forums",
        sort: sort,
        filters: Forums.filters(sort),
        scope: nil,
        groups: [],
        term: Reading.term(params["q"]),
        joined: false,
        unread: not is_nil(current_user(socket)) and params["unread"] == "1",
        rows: nil,
        before_id: if(is_binary(params["before"]), do: params["before"]),
        cursor: nil,
        remote: nil,
        next: nil,
        busy: false,
        problem: nil
      )

    case socket.assigns.live_action do
      :explore ->
        {:ok, local_page(socket, nil)}

      :forum ->
        user = current_user(socket)

        case Forums.open(user, params["id"]) do
          {:ok, group, :preview} ->
            {:ok, Phoenix.LiveView.redirect(socket, to: "/group/#{group.id}")}

          {:ok, group, :full} ->
            {:ok,
             reading(
               assign(socket,
                 group: group,
                 base: "/forums/#{group.id}",
                 page_title: Forums.title(group),
                 scope: Forums.scope(user, group),
                 moderator: Bonfire.Boundaries.can?(user, :mediate, group) == true
               )
             )}

          _ ->
            {:ok, Phoenix.LiveView.redirect(socket, to: "/forums/explore")}
        end

      :feed ->
        joined = socket.assigns.signed_in and params["joined"] == "1"
        scope = if joined, do: %{in_groups: [:joined]}
        {:ok, reading(assign(socket, joined: joined, scope: scope))}
    end
  end

  defp reading(socket, schedule \\ true) do
    a = socket.assigns

    if a.term != "" or a.unread or a.view != "feed" do
      {rows, next} =
        Reading.page(current_user(socket), a.scope, a.term, a.unread, a.before_id, a.view)

      if schedule and (a.unread or a.view == "following") and is_nil(a.before_id) and
           Phoenix.LiveView.connected?(socket),
         do: Process.send_after(self(), :refresh_forums, 45_000)

      assign(socket, rows: rows, next: next)
    else
      socket
    end
  end

  defp authorized?(user, %{group: %{id: id}}),
    do: match?({:ok, _, :full}, Forums.open(user, id))

  defp authorized?(user, %{live_action: :feed}), do: not is_nil(user)
  defp authorized?(_, _), do: false

  def handle_info(:refresh_forums, socket) do
    a = socket.assigns
    user = current_user(socket)

    if (a.unread or a.view == "following") and authorized?(user, a) do
      {:noreply, reading(socket)}
    else
      {:noreply, Phoenix.LiveView.redirect(socket, to: "/forums/explore")}
    end
  end

  defp local_page(socket, cursor) do
    {groups, next} = Forums.discover(current_user(socket), socket.assigns.term, cursor)
    assign(socket, groups: groups, cursor: next)
  end

  def handle_event("forum-library", %{"id" => id, "action" => action}, socket) do
    a = socket.assigns
    user = current_user(socket)

    with true <- a.signed_in and is_list(a.rows) and authorized?(user, a),
         :ok <- Library.change(user, a.rows, id, action) do
      {:noreply, reading(assign(socket, problem: nil), false)}
    else
      _ -> {:noreply, assign(socket, problem: l("無法更新，請重新載入並確認閱讀權限。"))}
    end
  end

  def handle_event("mark-forum-read", params, socket) do
    a = socket.assigns
    user = current_user(socket)

    if a.signed_in and a.unread and is_list(a.rows) and authorized?(user, a) do
      rows = Enum.filter(a.rows, &(params["row"] in ["page", &1.id]))
      if rows != [], do: Bonfire.Social.Seen.mark_seen(user, Enum.map(rows, &Map.take(&1, [:id])))

      {:noreply,
       Phoenix.LiveView.redirect(socket,
         to: Reading.url(a.base, a.sort, a.term, true, a.joined, a.before_id, a.view)
       )}
    else
      {:noreply, socket}
    end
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
