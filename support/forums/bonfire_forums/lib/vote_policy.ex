defmodule Bonfire.Forums.VotePolicy do
  @moduledoc "Optional MRF fallback for Community builds compiled without Dislike exclusion."
  @behaviour ActivityPub.MRF

  @impl true
  def filter(activity, _opts) do
    if downvote?(activity), do: {:reject, "Dislike disabled"}, else: {:ok, activity}
  end

  defp downvote?(%{"type" => "Dislike"}), do: true

  defp downvote?(%{"type" => type, "object" => object})
       when type in ["Announce", "Undo", "Create"],
       do: downvote?(object)

  defp downvote?(%{"type" => types} = activity) when is_list(types),
    do: Enum.any?(types, fn t -> is_binary(t) and downvote?(%{activity | "type" => t}) end)

  defp downvote?(_), do: false
end
