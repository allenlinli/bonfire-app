import { chromium } from 'playwright-core';
import { startInteractive, navigate } from './interactive.mjs';
import { env } from './access.mjs';

function fields(site) {
  return {
    userField: 'input[name="' + site.username + '"]',
    passField: 'input[name="' + site.password + '"][type="password"]',
    csrfField: 'input[type="hidden"][name="' + site.csrf + '"]',
  };
}
const options = { maxRedirects: 0, timeout: 10000 };

export async function launch() {
  const browser = await chromium.launch({
    channel: 'chrome', headless: true, chromiumSandbox: true, env,
    args: ['--disable-extensions', '--no-proxy-server', '--disable-breakpad'],
  });
  try {
    // The authenticated context never hosts the credential form. Its own request
    // client completes login before any interactive page exists.
    const context = await browser.newContext({serviceWorkers: 'block', acceptDownloads:false});
    const isolated = await browser.newContext({
      javaScriptEnabled: false, serviceWorkers: 'block', acceptDownloads: false,
    });
    // No page-originated traffic. Only the fixed requests below reach the server.
    await isolated.route('**/*', route => route.abort());
    const page = await isolated.newPage();
    page.setDefaultTimeout(5000);
    return { browser, context, page };
  } catch (e) {
    await browser.close();
    throw e;
  }
}

// Render server HTML in an inert document. Do not follow redirects, load external
// resources, execute page code or let a form choose the destination of a secret.
async function render(session, url) {
  const res = await session.context.request.get(url, options);
  try {
    if (res.status() !== 200 || !/^text\/html\b/i.test(res.headers()['content-type']))
      throw Error('bad_page');
    await session.page.setContent(await res.text(), { waitUntil: 'domcontentloaded' });
    if (await session.page.locator('base, iframe, frame, meta[http-equiv="refresh" i]').count())
      throw Error('unexpected_document');
  } finally { await res.dispose(); }
}

export async function prepare(session, site) {
  const url = site.origin + site.loginPath;
  await render(session, url);
  const {userField,passField,csrfField} = fields(site);
  const form = session.page.locator(site.form);
  if (await form.count() !== 1 || (await form.getAttribute('method'))?.toLowerCase() !== 'post' ||
      ![site.loginPath, url].includes(await form.getAttribute('action'))) throw Error('bad_form');
  for (const selector of [userField, passField, csrfField]) {
    if (await form.locator(selector).count() !== 1) throw Error('bad_fields');
  }
  if (!await form.locator(csrfField).inputValue()) throw Error('csrf_missing');
}

export async function login(session, site, account, checkTime) {
  const {userField,passField,csrfField} = fields(site);
  const form = session.page.locator(site.form);
  const user = form.locator(userField);
  const pass = form.locator(passField);
  await user.fill(account.user);
  await pass.fill(account.password);
  const payload = {
    [site.csrf]: await form.locator(csrfField).inputValue(),
    [site.username]: await user.inputValue(),
    [site.password]: await pass.inputValue(),
  };
  await session.page.setContent('<html></html>');
  checkTime();
  // Submit once. Never forward even a same-origin 307/308 with the login body.
  const res = await session.context.request.post(site.origin + site.loginPath, {
    ...options, form: payload, headers: { Origin: site.origin, Referer: site.origin + site.loginPath },
  });
  try {
    const location = res.headers().location;
    if (![302,303].includes(res.status()) || !location ||
        new URL(location, site.origin).origin !== site.origin) throw Error('login_failed');
  } finally { await res.dispose(); }
  await verify(session, site, checkTime);
  await session.page.context().close();
  session.page = null;
  checkTime();
  await startInteractive(session, site, checkTime);
}

export async function verify(session, site, checkTime) {
  checkTime();
  await render(session, site.origin + site.protectedPath);
  if (await session.page.locator(site.marker).count() !== 1) throw Error('no_account');
  checkTime();
}

export async function visit(session, site, screen, checkTime) {
  if (!Object.hasOwn(site.pages, screen)) throw Error('unknown_screen');
  checkTime();
  await navigate(session, site, site.pages[screen]);
  const page = session.page;
  if (await page.locator(site.form).count()) throw Error('signed_out');
  const summary = {
    screen, main: await page.locator('main, [role=main]').count() > 0,
    navigation: await page.locator('nav, [role=navigation]').count() > 0,
    forms: await page.locator('form').count(),
    articles: await page.locator('article').count(),
    buttons: await page.locator('button').count(),
  };
  checkTime();
  return summary;
}
