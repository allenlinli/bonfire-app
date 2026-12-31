"http://localhost:4092" = Bonfire.Web.Endpoint.url()
alias Bonfire.Forums
alias Bonfire.Forums.Reading
alias Bonfire.Social.Seen
alias Bonfire.Common.Repo
{:ok, reader} = Bonfire.Me.Users.by_username("forumtester")
{:ok, group, :full} = Forums.open(reader, "01MB2DF1WCXSFWYF9KPPY45NJ4")
scope = Forums.scope(reader, group)
{[result], nil} = Reading.page(reader, scope, "跨站測試 03", false, nil)
{[], nil} = Reading.page(reader, scope, "%_", false, nil)
{[], nil} = Reading.page(nil, scope, "", true, nil)
{joined, _} = Reading.page(reader, %{in_groups: [:joined]}, "跨站測試 03", false, nil)
true = Enum.any?(joined, &(&1.object == result.object))
{:ok, other, :full} = Forums.open(reader, "01MB2DZS327HTKNXBATRDR9S9A")
{[], nil} = Reading.page(reader, Forums.scope(reader, other), "跨站測試 03", false, nil)
{:error, :unavailable} = Forums.open(reader, result.object)

{:error, :verified} =
  Repo.transaction(fn ->
    Seen.mark_seen(reader, [%{id: result.id}])
    {[], nil} = Reading.page(reader, scope, "跨站測試 03", true, nil)
    {[_], nil} = Reading.page(reader, scope, "跨站測試 03", false, nil)
    Repo.rollback(:verified)
  end)

IO.puts("RESULT: scoped search, joined, guest, cross-group isolation and Seen rollback passed")
