defmodule Bonfire.Forums.Web.Routes do
  @behaviour Bonfire.UI.Common.RoutesModule
  defmacro __using__(_) do
    quote do
      scope "/forums" do
        pipe_through(:browser)

        unless Application.compile_env(:bonfire_forums, :public_read, false) do
          pipe_through(:user_required)
        end

        live("/", Bonfire.Forums.Web.ForumsLive, :feed)
        live("/explore", Bonfire.Forums.Web.ForumsLive, :explore)
        live("/:id", Bonfire.Forums.Web.ForumsLive, :forum)
      end
    end
  end
end
