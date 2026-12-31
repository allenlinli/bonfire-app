"http://localhost:4092" = Bonfire.Web.Endpoint.url()
alias Bonfire.Common.Repo
alias Bonfire.Forums
alias Bonfire.Forums.Reading
{:ok, owner} = Bonfire.Me.Users.by_username("forumreader")
{:ok, outsider} = Bonfire.Me.Users.by_username("forumtester")

{:error, :verified} =
  Repo.transaction(fn ->
    marker = "forumcheck" <> Integer.to_string(System.system_time(:millisecond))

    {:ok, group} =
      Bonfire.Classify.Categories.create(owner, %{
        type: :group,
        name: marker,
        membership: "invite_only",
        visibility: "members:private",
        default_content_visibility: "members:private",
        is_public: false
      })

    {:ok, _, :full} = Forums.open(owner, group.id)
    true = Bonfire.Boundaries.can?(owner, :mediate, group)
    false = Bonfire.Boundaries.can?(outsider, :mediate, group) == true

    {:ok, _} =
      Bonfire.Posts.publish(
        current_user: owner,
        publish_in: group.id,
        boundary: "members:private",
        skip_federation: true,
        post_attrs: %{post_content: %{html_body: "<p>#{marker}</p>"}}
      )

    {[_ | _], _} = Reading.page(owner, nil, marker, false, nil)

    for user <- [nil, outsider] do
      false = match?({:ok, _, :full}, Forums.open(user, group.id))
      {[], nil} = Reading.page(user, nil, marker, false, nil)
      {[], nil} = Reading.page(user, Forums.scope(owner, group), marker, false, nil)
    end

    Repo.rollback(:verified)
  end)

IO.puts("RESULT: private group, owner, non-member and guest boundaries passed")
