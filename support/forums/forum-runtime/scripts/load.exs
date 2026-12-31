# Only for the dedicated local community release. Use the normal Mix path dependency for builds.
config = Application.fetch_env!(:activity_pub, :instance)
Application.put_env(:activity_pub, :instance, Keyword.put(config, :federating, true))
previous = Code.compiler_options()
Code.compiler_options(ignore_module_conflict: true)
Application.put_env(:bonfire_forums, :public_read, true)
# This release omits Mix. The Groups router checks Mix.env/0 while expanding its macros.
release_only = not Code.ensure_loaded?(Mix)

if release_only do
  defmodule Mix do
    def env, do: :prod
  end
end

for name <- ~w(catalog forums vote_policy library reading web/routes web/forums_live) do
  Code.compile_file("/forums/lib/#{name}.ex")
end

# This isolated release predates the compile-time Dislike exclusion.
Code.eval_file("/scripts/votes.exs")

before = Bonfire.Web.Router.__routes__() |> Enum.map(&{&1.verb, &1.path})

defmodule Bonfire.Web.Router do
  use Bonfire.Web.Router.Routes
  use Bonfire.Forums.Web.Routes
end

after_load = Bonfire.Web.Router.__routes__() |> Enum.map(&{&1.verb, &1.path})
IO.inspect({before -- after_load, after_load -- before}, label: "route changes")
Code.compiler_options(previous)
if release_only, do: :code.delete(Mix)

if Bonfire.Web.Endpoint.url() == "http://localhost:4092" do
  Code.eval_file("/scripts/catch_up.exs")
  ForumCatchUp.start()
end
