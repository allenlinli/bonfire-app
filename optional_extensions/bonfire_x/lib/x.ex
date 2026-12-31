defmodule Bonfire.X.Provider do
  @moduledoc "Optional X connector for Bonfire RSS. HTTP transport is supplied by the host."
  def oauth,
    do:
      {"https://x.com/i/oauth2/authorize", "https://api.x.com/2/oauth2/token",
       "tweet.read users.read follows.read"}

  def enabled?, do: System.get_env("BONFIRE_RSS_X_ENABLE_PAID_READS") == "true"
  def loopback?, do: false

  def token_options(form, config),
    do: [form: form, auth: {:basic, config.id <> ":" <> config.secret}]

  def load(token, request) do
    with {:ok, %{"data" => %{"id" => id}}} when is_binary(id) <-
           request.("https://api.x.com/2/users/me", auth: {:bearer, token}),
         true <- Regex.match?(~r/^\d+$/, id),
         {:ok, %{"data" => posts, "includes" => %{"users" => users}}}
         when is_list(posts) and is_list(users) <-
           request.("https://api.x.com/2/users/#{id}/timelines/reverse_chronological",
             auth: {:bearer, token},
             params: [
               max_results: 10,
               expansions: "author_id",
               "tweet.fields": "created_at,author_id",
               "user.fields": "name,username"
             ]
           ) do
      authors = Map.new(users, &{&1["id"], &1})

      rows =
        for %{"id" => post, "text" => text, "author_id" => uid, "created_at" => time} <- posts,
            %{"username" => handle, "name" => name} <- [authors[uid]],
            Regex.match?(~r/^[a-zA-Z0-9_]+$/, handle),
            Regex.match?(~r/^\d+$/, post),
            do: %{
              title: name <> " @" <> handle,
              text: text,
              time: time,
              url: "https://x.com/#{handle}/status/#{post}"
            }

      {:ok, rows, false}
    else
      _ -> {:error, :unavailable}
    end
  end
end
