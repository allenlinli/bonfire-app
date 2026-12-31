// Only the post-login page is addressable. No tool accepts a page ID, a script,
// a storage-state path or a Playwright connection.
function allowed(url, site) {
  try {
    const u = new URL(url);
    return u.origin === site.origin && !u.username && !u.password &&
      u.protocol === 'http:' && ![site.loginPath, site.loginPath + '/'].includes(u.pathname);
  } catch { return false; }
}

export async function startInteractive(session, site, checkTime) {
  const { context, browser } = session;
  if (session.page || context.pages().length) throw Error('unexpected_page');
  await context.route('**/*', route => {
    const req = route.request();
    const ok = allowed(req.url(),site) &&
      (!req.isNavigationRequest() || req.frame() === session.page?.mainFrame());
    return (ok ? route.continue() : route.abort()).catch(() => {});
  });
  // Leave native Phoenix WebSockets alone. Only intercept connections to other origins.
  const wsOrigin = site.origin.replace(/^http:/,'ws:');
  await context.routeWebSocket(url => url.origin !== wsOrigin, ws => ws.close());
  const page = session.page = await context.newPage();
  page.setDefaultTimeout(5000);
  page.setDefaultNavigationTimeout(15000);
  const stop = () => { void browser.close().catch(() => {}); };
  page.on('close', stop);
  page.on('crash', stop);
  page.on('popup', popup => { void popup.close().catch(() => {}); });
  page.on('framenavigated', frame => {
    if (frame === page.mainFrame() && !allowed(frame.url(), site)) stop();
  });
  checkTime();
  await navigate(session,site,site.protectedPath);
  await page.locator(site.marker).first().waitFor({state:'attached'});
  checkTime();
}

export async function safePage(session, site) {
  const page = session.page;
  if (!page || page.isClosed() || !allowed(page.url(),site) ||
      await page.locator(site.form).count() || await page.locator('input[type=password]:visible').count())
    throw Error('private_or_signed_out');
  return page;
}

export async function navigate(session, site, path) {
  if (!path.startsWith('/') || path.startsWith('//') || path.includes('\\') || /[\x00-\x1f]/.test(path))
    throw Error('invalid_path');
  const url = new URL(path, site.origin);
  if (!allowed(url,site)) throw Error('invalid_path');
  const response = await session.page.goto(url.href, { waitUntil:'domcontentloaded' });
  if (response && !response.ok()) throw Error('page_unavailable');
  await safePage(session, site);
}

function target(page, a) {
  const locator = a.selector ? page.locator('css=' + a.selector) :
    a.text ? page.getByText(a.text, {exact:true}) : null;
  if (!locator) throw Error('missing_target');
  return a.index == null ? locator : locator.nth(a.index);
}

function liveConnected() {
  const root = document.querySelector('[data-phx-main]') || document.querySelector('[data-phx-session]');
  return !!root && root.classList.contains('phx-connected') &&
    (!window.liveSocket?.isConnected || window.liveSocket.isConnected());
}

async function state(page) {
  return {
    path: new URL(page.url()).pathname,
    viewport: page.viewportSize(),
    liveViewConnected: await page.evaluate(liveConnected),
  };
}

export async function interact(session, site, a, checkTime) {
  const page = await safePage(session, site);
  checkTime();
  switch (a.action) {
    case 'navigate': await navigate(session, site, a.path); break;
    case 'back': await page.goBack({ waitUntil:'domcontentloaded' }); break;
    case 'forward': await page.goForward({ waitUntil:'domcontentloaded' }); break;
    case 'reload': await page.reload({ waitUntil:'domcontentloaded' }); break;
    case 'click':
      if (a.x != null && a.y != null) await page.mouse.click(a.x, a.y);
      else await target(page,a).click();
      break;
    case 'hover': await target(page,a).hover(); break;
    case 'fill': await target(page,a).fill(a.value); break;
    case 'select': await target(page,a).selectOption({value:a.value}); break;
    case 'press':
      if (a.selector || a.text) await target(page,a).press(a.key);
      else await page.keyboard.press(a.key);
      break;
    case 'scroll': await page.mouse.wheel(a.dx ?? 0, a.dy ?? 500); break;
    case 'resize': await page.setViewportSize({width:a.width, height:a.height}); break;
    case 'wait':
      if (a.liveView) await page.waitForFunction(liveConnected, undefined, {timeout: a.timeoutMs ?? 10000});
      else await target(page,a).waitFor({state:a.hidden ? 'hidden':'visible', timeout:a.timeoutMs ?? 5000});
      break;
    case 'snapshot': {
      const view = await page.evaluate(() => {
        const controls = [];
        const query = 'a, button, input, textarea, select, [role=button], [contenteditable=true], [phx-click]';
        for (const el of document.querySelectorAll(query)) {
          const r = el.getBoundingClientRect();
          if (!r.width || !r.height || r.bottom <= 0 || r.top >= innerHeight ||
              r.right <= 0 || r.left >= innerWidth || getComputedStyle(el).visibility !== 'visible') continue;
          controls.push({
            tag: el.localName,
            selector: el.id ? '#' + CSS.escape(el.id) : undefined,
            label: (el.getAttribute('aria-label') || el.innerText || el.getAttribute('placeholder') ||
              el.getAttribute('title') || '').trim().slice(0,100),
            x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2),
          });
          if (controls.length === 100) break;
        }
        return { text: document.body.innerText.slice(0,12000), controls };
      });
      return {...await state(page), ...view};
    }
    case 'screenshot': {
      const image = await page.screenshot({ type:'jpeg', quality:84,
        mask:[page.locator('input[type=password],input[autocomplete="one-time-code"]')],
        timeout:10000 });
      return { image };
    }
    default: throw Error('unknown_action');
  }
  checkTime();
  return state(page);
}
