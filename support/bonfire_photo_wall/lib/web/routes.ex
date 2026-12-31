defmodule Bonfire.PhotoWall.Web.Routes do
  @behaviour Bonfire.UI.Common.RoutesModule
  defmacro __using__(_) do
    quote do
      scope "/photos" do
        pipe_through(:browser)
        pipe_through(:user_required)
        live("/", Bonfire.PhotoWall.Web.PhotoWallLive, :index)
      end
    end
  end
end
