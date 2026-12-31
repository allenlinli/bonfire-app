defmodule ForumLab do
  alias Bonfire.Me.Users
  def show(x), do: IO.inspect(x, label: "RESULT", limit: 25, width: 230)

  def check do
    show(
      {Bonfire.Web.Endpoint.url(), ActivityPub.Config.federating?(),
       System.get_env("SSRF_ALLOW_HOSTS"), Bonfire.Federate.ActivityPub.federating?()}
    )
  end

  def user(name) do
    {:ok, u} = Users.by_username(name)
    u
  end

  def post("01MB2DEAPPSB7MVVRDGR5R6NE1" = id, body) do
    "http://localhost:4096" = Bonfire.Web.Endpoint.url()

    {:ok, p} =
      Bonfire.Posts.publish(
        current_user: user("labhost"),
        post_attrs: %{post_content: %{html_body: "<p>#{body}</p>"}},
        publish_in: id,
        boundary: "public"
      )

    show({p.id, Bonfire.Common.URIs.canonical_url(p)})
  end
end
