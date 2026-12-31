# Integration check on the local test instance, rolling back all library changes.
"http://localhost:4092" = Bonfire.Web.Endpoint.url()
alias Bonfire.Forums.{Library, Reading}
alias Bonfire.Forums.Web.ForumsLive
alias Bonfire.Common.Repo
alias Bonfire.Notify.Bells
alias Bonfire.Social.Bookmarks
{:ok, u} = Bonfire.Me.Users.by_username("forumtester")
{:ok, other} = Bonfire.Me.Users.by_username("forumreader")

mount = fn user, params ->
  socket = %Phoenix.LiveView.Socket{
    assigns: %{
      __changed__: %{},
      current_user: user,
      live_action: :feed,
      flash: %{},
      __context__: %{}
    }
  }

  {:ok, s} = ForumsLive.mount(params, %{}, socket)
  s
end

change = fn s, id, action ->
  {:noreply, next} =
    ForumsLive.handle_event("forum-library", %{"id" => id, "action" => action}, s)

  nil = next.assigns.problem
  next
end

rows = fn user, view -> mount.(user, %{"view" => view}).assigns.rows end

{:error, :verified} =
  Repo.transaction(fn ->
    records =
      for {q, host} <- [
            {"distro", "programming.dev"},
            {"10k", "piefed.social"},
            {"null pointer exception", "community.nodebb.org"}
          ] do
        s = mount.(u, %{"q" => q})
        r = Enum.find(s.assigns.rows, &(Library.source(&1) == host))
        true = r.trackable
        :unavailable = Library.change(u, [r], "not-on-page", "save")
        :unavailable = Library.change(nil, [r], r.id, "watch")
        s = change.(s, r.id, "save")
        s = change.(s, r.id, "watch")
        true = Bookmarks.bookmarked?(u, r.object)
        true = Bells.enabled?(u, r.root)
        true = Enum.any?(Bells.subscribers([r.root], other), &(&1.id == u.id))
        true = Enum.any?(s.assigns.rows, &(&1.id == r.id and &1.saved and &1.following))
        IO.inspect({host, r.uri, Reading.label(r)}, label: "RESULT", width: 450)
        r
      end

    for view <- ["saved", "following"] do
      s = mount.(u, %{"view" => view})

      html =
        ForumsLive.render(s.assigns) |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

      true = html =~ "已收藏" and html =~ "✓ 追蹤中"

      if view == "following" do
        for {parent, comment} <- [
              {"programming.dev", "https://programming.dev/comment/25172269"},
              {"piefed.social", "https://piefed.social/comment/14329288"}
            ] do
          id = Enum.find(records, &(Library.source(&1) == parent)).object

          true =
            Enum.any?(s.assigns.rows, &(&1.root == id and &1.uri == comment and &1.following))
        end
      end

      # Export only the test's public articles, never an account's other items.
      if Process.get(:forum_receipt) do
        roots = Enum.map(records, & &1.object)

        public =
          Enum.filter(
            s.assigns.rows,
            &(&1.root in roots and
                Library.source(&1) in ["community.nodebb.org", "programming.dev", "piefed.social"])
          )

        data =
          Enum.map(public, fn r ->
            %{
              title: Reading.label(r),
              source: r.uri,
              object: r.object,
              root: r.root,
              saved: r.saved,
              watch: r.following
            }
          end)

        Process.put({:sample, view}, data)
      end

      for r <- records do
        true = Enum.any?(s.assigns.rows, &(&1.object == r.object))
        false = Enum.any?(rows.(other, view), &(&1.object == r.object))
      end

      IO.inspect({view, length(s.assigns.rows), :remounted, :isolated}, label: "RESULT")
    end

    for r <- records do
      s = mount.(u, %{"view" => "saved"})
      change.(s, r.id, "unsave")
      false = Bookmarks.bookmarked?(u, r.object)
      true = Bells.enabled?(u, r.root)
      change.(mount.(u, %{"view" => "following"}), r.id, "unwatch")
      false = Bells.enabled?(u, r.root)
      false = Enum.any?(Bells.subscribers([r.root], other), &(&1.id == u.id))
    end

    {:ok, g, :full} = Bonfire.Forums.open(u, "01MB2DF1WCXSFWYF9KPPY45NJ4")
    scope = Bonfire.Forums.scope(u, g)
    {lab, _} = Reading.page(u, scope, "", false, nil)
    reply = Enum.find(lab, &(&1.object != &1.root))
    :ok = Library.change(u, lab, reply.id, "watch")
    true = Bells.enabled?(u, reply.root)
    {watched, _} = Reading.page(u, scope, "", false, nil, "following")

    true =
      Enum.all?([reply.object, reply.root], fn id -> Enum.any?(watched, &(&1.object == id)) end)

    :ok = Library.change(u, lab, reply.id, "unwatch")
    false = Bells.enabled?(u, reply.root)
    IO.puts("RESULT: nested reply watches the root and both appear together")
    Repo.rollback(:verified)
  end)

if Process.get(:forum_receipt) do
  data = Map.new(~w(saved following), fn v -> {v, Process.get({:sample, v})} end)

  File.write!(
    "/tmp/bonfire-forum-check.json",
    Jason.encode!(Map.put(data, :utc, DateTime.utc_now()), pretty: true)
  )
end

IO.puts("RESULT: library checks passed, rolled back")
