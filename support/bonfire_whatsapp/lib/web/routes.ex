defmodule Bonfire.WhatsApp.Web.Routes do
  @behaviour Bonfire.UI.Common.RoutesModule

  defmacro __using__(_) do
    quote do
      scope "/auth/whatsapp", Bonfire.WhatsApp.Web do
        get "/webhook", WebhookController, :verify, log: false
        post "/webhook", WebhookController, :receive_event, log: false
        get "/river.jpg", AssetsController, :river
        get "/watch.js", AssetsController, :watch
      end

      scope "/auth/whatsapp", Bonfire.WhatsApp.Web do
        pipe_through :browser
        get "/", AuthController, :show
        get "/status", AuthController, :status, log: false
        get "/confirm", AuthController, :show, log: false
        post "/:step", AuthController, :advance, log: false
      end
    end
  end
end
