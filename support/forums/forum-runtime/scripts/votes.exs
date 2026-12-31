alias Bonfire.Forums.VotePolicy
instance = Application.fetch_env!(:activity_pub, :instance)
policies = Enum.uniq([VotePolicy | ActivityPub.MRF.get_policies()])
Application.put_env(:activity_pub, :instance, Keyword.put(instance, :rewrite_policy, policies))
^policies = ActivityPub.MRF.get_policies()

for type <- ["Dislike", ["Dislike", "Activity"]] do
  vote = %{"type" => type}
  undo = %{"type" => "Undo", "object" => vote}

  for data <- [
        vote,
        undo,
        %{"type" => "Announce", "object" => vote},
        %{"type" => "Announce", "object" => undo}
      ] do
    {:reject, _} = ActivityPub.MRF.filter(data, is_local: false)
  end
end

like = %{"type" => "Like"}

for data <- [like, %{"type" => "Undo", "object" => like}] do
  {:ok, ^data} = VotePolicy.filter(data, [])
end

IO.inspect(policies, label: "RESULT", width: 300)
