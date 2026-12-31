# Explicit public objects only. No follows, votes, replies, or scheduled imports.
{:ok, reader} = Bonfire.Me.Users.by_username("forumtester")

targets = [
  {"https://sh.itjust.works/c/test", "", "https://sh.itjust.works/post/50872942"},
  {"https://tarte.nuage-libre.fr/c/testpiefed", "",
   "https://tarte.nuage-libre.fr/c/testpiefed/p/297160/test"},
  {"https://community.nodebb.org/category/4", "?page=213",
   "https://community.nodebb.org/post/107711"}
]

targets
|> Task.async_stream(
  fn {group, page, uri} ->
    result =
      with {:ok, actor} <- ActivityPub.Actor.get_cached(ap_id: group),
           true <- actor.data["outbox"] == group <> "/outbox",
           {:ok, %{status: 200, body: body}} <-
             Req.get(group <> "/outbox" <> page,
               headers: [accept: "application/activity+json"],
               retry: false,
               redirect: false
             ),
           data = if(is_binary(body), do: Jason.decode!(body), else: body),
           %{
             "type" => "Announce",
             "actor" => ^group,
             "object" => %{
               "type" => "Create",
               "object" => %{"id" => ^uri, "audience" => ^group} = post
             }
           } = entry <-
             Enum.find(data["orderedItems"], fn i ->
               match?(%{"object" => %{"object" => %{"id" => ^uri}}}, i)
             end),
           true <-
             "https://www.w3.org/ns/activitystreams#Public" in List.wrap(post["to"]) and
               post["sensitive"] != true,
           {:ok, _} <-
             ActivityPub.Federator.Fetcher.fetch_object_from_id(uri,
               user_id: reader.id,
               fetch_replies: false
             ),
           {:ok, _} <-
             ActivityPub.Federator.Transformer.handle_incoming(entry,
               user_id: reader.id,
               fetch_replies: false
             ) do
        :processed
      else
        {:error, x} when is_atom(x) -> x
        _ -> :not_processed
      end

    IO.inspect({group, result}, label: "RESULT")
  end, timeout: 90000, on_timeout: :kill_task)
|> Stream.run()
