defmodule Bonfire.Forums.VotePolicyTest do
  use ExUnit.Case, async: true
  alias Bonfire.Forums.VotePolicy

  test "ignore direct and forwarded Dislike without affecting Like or Undo Like" do
    for type <- ["Like", "Dislike"] do
      vote = %{"type" => type}

      for object <- [vote, %{"type" => "Undo", "object" => vote}],
          activity <- [object, %{"type" => "Announce", "object" => object}] do
        if type == "Like" do
          assert {:ok, ^activity} = VotePolicy.filter(activity, [])
        else
          assert {:reject, _} = VotePolicy.filter(activity, [])
        end
      end
    end
  end
end
