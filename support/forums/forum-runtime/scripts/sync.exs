{:ok, reader} = Bonfire.Me.Users.by_username("forumreader")
{:ok, actor} = ActivityPub.Actor.get_cached(ap_id: "https://programming.dev/c/linux")
url = "https://programming.dev/c/linux/outbox"
^url = actor.data["outbox"]

{:ok, %{status: 200, body: body}} =
  Req.get(url, headers: [accept: "application/activity+json"], redirect: false)

data = if is_binary(body), do: Jason.decode!(body), else: body

data["orderedItems"]
|> Enum.drop(1)
|> Enum.take(6)
|> Task.async_stream(
  fn entry = %{
       "type" => "Announce",
       "actor" => "https://programming.dev/c/linux",
       "id" => id,
       "object" => %{"object" => %{"id" => post, "name" => title}}
     } ->
    result =
      with {:ok, _} <-
             ActivityPub.Federator.Fetcher.fetch_object_from_id(post,
               user_id: reader.id,
               fetch_replies: false
             ),
           true <- get_in(entry, ["object", "object", "audience"]) == actor.data["id"] do
        ActivityPub.Federator.Transformer.handle_incoming(entry,
          user_id: reader.id,
          fetch_replies: false
        )
      end

    IO.inspect({id, title, if(is_tuple(result), do: elem(result, 0), else: :skipped)},
      label: "Fetched"
    )
  end, timeout: 90000, max_concurrency: 2, on_timeout: :kill_task)
|> Stream.run()
