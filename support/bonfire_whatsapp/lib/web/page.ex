defmodule Bonfire.WhatsApp.Web.Page do
  use Phoenix.Component
  require Bonfire.Common.Config
  @external_resource Path.join(__DIR__, "page.css")
  @css File.read!(@external_resource)

  @doc "Localized sign-in and registration, with a manual alternative to automatic continuation."
  def render(assigns) do
    assigns = Map.put(assigns, :css, @css)
    ~H"""
    <!doctype html>
    <html lang={"es"}>
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="theme-color" content="#fffdf8" />
        <title>WhatsApp · {@app}</title>
        <style><%= Phoenix.HTML.raw(@css) %></style>
        <script :if={@stage in [:waiting, :received] and is_nil(@error)} defer src="/auth/whatsapp/watch.js"></script>
      </head>
      <body>
        <main>
          <div class="scene"><img src="/auth/whatsapp/river.jpg" alt="" fetchpriority="high" /></div>
          <div class="panel">
            <section>
              <a class="brand" href="/">
                <svg width="33" height="39" viewBox="0 0 32 38" fill="none" aria-hidden="true">
                  <path d="M14 1C16 10 4 13 8 22C5 21 4 18 4 16C-5 29 6 37 16 37C27 37 36 26 27 13C27 17 25 19 23 20C26 10 19 4 14 1Z" fill="#ee602c"/>
                  <path d="M16 37C6 35 11 26 16 21C16 26 23 27 21 33C21 35 19 37 16 37Z" fill="#ffbe59"/>
                </svg>
                {@app}
              </a>
              <div :if={@error} role="alert">{message(@error)}</div>
              <%= case @stage do %>
                <% :start -> %>
                  <h1>{"¡Qué bueno verte!"}</h1>
                  <p>{"Inicia sesión o crea tu cuenta para unirte a la comunidad."}</p>
                  <.form for={@form} id="wa-start" action="/auth/whatsapp/start">
                    <button><.whatsapp />{"Continuar con WhatsApp"}</button>
                  </.form>
                  <div class="divider">{"o"}</div>
                  <a href="/login" class="button secondary">
                    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" aria-hidden="true">
                      <rect x="2.4" y="4.7" width="19.2" height="14.6" rx="3"/><path d="m3.5 6.5 8.5 6 8.5-6"/>
                    </svg>
                    {"Continuar con correo electrónico"}
                  </a>
                  <p class="note">{"Si es tu primera vez, también te pediremos verificar tu correo."}</p>
                <% stage when stage in [:waiting, :received] -> %>
                  <h1>{"Verifica tu WhatsApp"}</h1>
                  <p>{"Envía el mensaje que preparamos y vuelve aquí. Continuaremos automáticamente."}</p>
                  <a :if={@link} class="button" id="open-wa" href={@link} target="_blank" rel="noopener noreferrer">
                    <.whatsapp />{"Abrir WhatsApp"} <span aria-hidden="true">↗</span>
                  </a>
                  <div class="status" role="status">
                    <span class="pulse"></span>
                    {if stage == :waiting, do: "Esperando tu mensaje…", else: "Mensaje recibido"}
                  </div>
                  <.form for={@form} action="/auth/whatsapp/verify" id="wa-verify">
                    <input name="ref" type="hidden" value={@challenge.id} />
                    <button class="text">{"Ya lo envié"}</button>
                  </.form>
                  <p class="note">{"El mensaje es válido por 5 minutos. Envíalo solo si tú iniciaste el proceso."}</p>
                <% :profile -> %>
                  <div class="success">✓ {"WhatsApp verificado"}</div>
                  <h1>{"Crea tu perfil"}</h1>
                  <.profile form={@form} challenge={@challenge} extra={@extra} />
                <% stage when stage in [:email, :device] -> %>
                  <div class="success">✓ {"WhatsApp verificado"}</div>
                  <h1>{"Revisa tu correo"}</h1>
                  <p :if={stage == :email}>{"Te enviamos un enlace a"} <strong>{@challenge.email}</strong> {"para completar tu registro."}</p>
                  <p :if={stage == :device}>{"Para entrar desde un navegador nuevo, confirma el enlace que enviamos al correo de tu cuenta."}</p>
                  <p class="note">{"Abre el enlace en este navegador dentro de los próximos 15 minutos."}</p>
                  <details :if={stage == :email}>
                    <summary>{"Cambiar el correo o reenviar el enlace"}</summary>
                    <.profile form={@form} challenge={@challenge} extra={@extra} />
                  </details>
                <% stage when stage in [:confirm, :confirm_device] -> %>
                  <h1>{if stage == :confirm, do: "Confirma tu correo", else: "Confirma el acceso"}</h1>
                  <p :if={stage == :confirm}>{"Continúa con"} <strong>{@challenge.email}</strong> {"y el WhatsApp que verificaste."}</p>
                  <p>{"Recordaremos este navegador durante 30 días para que puedas entrar con WhatsApp."}</p>
                  <.form for={@form} action="/auth/whatsapp/confirm" id="wa-confirm">
                    <input name="token" type="hidden" value={@token} />
                    <button>{"Confirmar y continuar"}</button>
                  </.form>
                <% :link -> %>
                  <h1>{"Vincula tu cuenta"}</h1>
                  <p>{"Ya existe una cuenta con"} <strong>{@challenge.email}</strong>{". Conservaremos tu perfil actual."}</p>
                  <.form :if={@signed_in} for={@form} action="/auth/whatsapp/link" id="wa-link">
                    <label class="check"><input type="checkbox" name="accept" value="yes" required />{"Quiero usar este WhatsApp para iniciar sesión."}</label>
                    <button>{"Vincular WhatsApp"}</button>
                  </.form>
                  <a :if={!@signed_in} class="button" href="/login?go=%2Fauth%2Fwhatsapp">{"Iniciar sesión en mi cuenta"}</a>
                <% :signed_in -> %>
                  <h1>{"Ya iniciaste sesión"}</h1>
                  <a class="button" href="/">{"Volver al inicio"}</a>
                <% stage -> %>
                  <h1>{"No se pudo continuar"}</h1>
                  <p>{message(stage)}</p>
              <% end %>
              <footer :if={!@signed_in and @stage != :start}>
                <.form for={@form} id="wa-restart" action="/auth/whatsapp/cancel">
                  <button class="text">{"Empezar de nuevo"}</button>
                </.form>
                <a :if={@stage != :link} href="/login">{"Usar correo electrónico"}</a>
              </footer>
            </section>
          </div>
        </main>
      </body>
    </html>
    """
  end

  defp profile(assigns) do
    ~H"""
    <.form for={@form} action="/auth/whatsapp/profile" id="wa-profile">
      <label for="username">{"Nombre de usuario"}</label>
      <div class="field">
        <span aria-hidden="true">@</span>
        <input id="username" name="username" value={@challenge.username} autocomplete="username"
               pattern="[a-zA-Z0-9_]{3,30}" placeholder={"tu_nombre"} aria-describedby="name-help" required />
      </div>
      <small id="name-help">{"De 3 a 30 letras, números o guiones bajos."}</small>
      <label for="email">{"Correo electrónico"}</label>
      <input id="email" name="email" type="email" autocomplete="email" value={@challenge.email}
             placeholder={"nombre@ejemplo.com"} maxlength="254" required />
      <label class="check"><input type="checkbox" name="conduct" value="yes" required />
        <span>{"He leído el"} <a href="/conduct" target="_blank">{"código de conducta"}</a>
        <span :if={Bonfire.Common.Config.get([:terms, :privacy])}>{" y la "}<a href="/privacy" target="_blank">{"política de privacidad"}</a></span>{"."}</span>
      </label>
      <label :if={@extra} class="check"><input type="checkbox" name="extra" value="yes" required />{@extra}</label>
      <button>{"Verificar mi correo"} <span aria-hidden="true">→</span></button>
    </.form>
    """
  end

  defp whatsapp(assigns) do
    ~H"""
    <svg width="23" height="23" viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path d="M3.6 16.8a9.75 9.75 0 1 1 3.5 3.6L2 22l1.6-5.2Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
      <path d="M8.2 6.8c.5-.1.9-.1 1.1.4l1 2.3c.2.4-.5 1.2-1 1.7.8 1.7 2 2.7 3.8 3.5.5-.5 1-1.5 1.5-1.4l2.5 1.2c.4.2.2 1.1 0 1.6-.6 1.3-2.2 1.7-3.5 1.3-3.2-1-6.1-3.6-7-6.6-.6-1.7.4-3.8 1.6-4Z" fill="currentColor"/>
    </svg>
    """
  end

  defp message(:unavailable), do: "No pudimos identificar tu cuenta de WhatsApp. Continúa con tu correo."
  defp message(:expired), do: "La solicitud venció o se abrió en otro navegador. Usa el navegador original o empieza de nuevo."
  defp message(:limit), do: "Demasiados intentos. Vuelve a intentarlo más tarde."
  defp message(:invalid_profile), do: "Revisa el nombre de usuario, el correo y las casillas de aceptación."
  defp message(:native_login), do: "Inicia sesión con la cuenta correspondiente a tu correo verificado."
  defp message(:conflict), do: "Ya existe una vinculación de WhatsApp. Usa tu cuenta original."
  defp message(:registration), do: "No pudimos crear tu cuenta. Revisa tu nombre de usuario y si necesitas una invitación."
  defp message(:delivery), do: "No se pudo enviar el correo. Inténtalo de nuevo."
  defp message(_), do: "Aún no recibimos el mensaje. Espera un momento y vuelve a intentarlo."
end
