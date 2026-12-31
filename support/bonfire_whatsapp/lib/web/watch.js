// Wait for the signed webhook even if the user returns from WhatsApp before it arrives.
const form = document.getElementById("wa-verify");
if (form) {
  let busy = false;
  let done = false;
  let timer;

  async function check() {
    if (busy || done || document.hidden) return;
    clearTimeout(timer);
    busy = true;
    try {
      const response = await fetch("/auth/whatsapp/status", {
        cache: "no-store",
        signal: AbortSignal.timeout(8000)
      });
      if (!response.ok) return;
      const { stage, ref } = await response.json();
      if (stage === "waiting" && ref === form.elements.ref.value) return;

      done = true;
      if (stage === "received" && ref === form.elements.ref.value) {
        form.requestSubmit();
      } else {
        window.location.replace("/auth/whatsapp");
      }
    } catch {
      // A mobile browser can briefly lose connectivity on return.
    } finally {
      busy = false;
      if (!done) timer = setTimeout(check, 2200);
    }
  }

  form.addEventListener("submit", () => { done = true; });
  document.addEventListener("visibilitychange", check);
  window.addEventListener("pageshow", event => {
    if (event.persisted) window.location.reload();
    else check();
  });
  check();
}
