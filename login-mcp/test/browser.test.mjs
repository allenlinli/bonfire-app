import { sites } from '../policy.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { launch, prepare, login, visit } from '../browser.mjs';

test('isolated Chrome and a disposable local app, no vault or real account', async t => {
  let redirect = false;
  let unsafe = false;
  const requests = [];
  const account = {user:'fixture@example.invalid',password:'fake+&= /%中文'};
  const app = createServer(async (req,res) => {
    requests.push(req.method + ' ' + req.url);
    res.setHeader('Content-Type','text/html; charset=utf-8');
    if (req.url === '/login' && req.method === 'GET') {
      res.setHeader('Set-Cookie','test=initial; Path=/; HttpOnly');
      return res.end(`<form method="post" action="${unsafe?'/other':'/login'}" id="login-form">
        <input type="hidden" name="_csrf_token" value="fixture">
        <input name="login_fields[email_or_username]">
        <input type="password" name="login_fields[password]"></form>
        <script>fetch('/script-ran')</script>`);
    }
    if (req.url === '/login' && req.method === 'POST') {
      let raw = '';
      for await (const chunk of req) raw += chunk;
      const fields = new URLSearchParams(raw);
      if (req.headers.cookie === 'test=initial' && fields.get('_csrf_token') === 'fixture' &&
           fields.get('login_fields[email_or_username]') === account.user &&
           fields.get('login_fields[password]') === account.password) {
        res.writeHead(redirect ? 307 : 303, {
          Location: redirect ? '/unexpected' : '/feed/local', 'Set-Cookie':'test=ok; Path=/; HttpOnly',
        });
        return res.end();
      }
    }
    if (req.headers.cookie === 'test=ok') {
      if (req.url === '/switch-user') return res.end('<main id="switch-user">fixture@example.invalid</main>');
      if (req.url === '/feed/local') return res.end('<main><article>fixture@example.invalid</article></main>');
    }
    res.writeHead(403).end();
  });
  app.listen(0,'127.0.0.1');
  await once(app,'listening');
  t.after(() => {app.close();app.closeAllConnections();});
  const site = {...sites.bonfire, origin:'http://127.0.0.1:' + app.address().port};
  const session = await launch();
  t.after(() => session.browser.close());
  unsafe = true;
  await assert.rejects(prepare(session,site),/bad_form/);
  unsafe = false;
  await prepare(session,site);
  const formPage = session.page;
  await login(session,site,account,()=>{});
  assert.equal(formPage.isClosed(), true);
  assert.notEqual(session.page, formPage);
  assert.deepEqual(await visit(session,site,'feed',()=>{}),
    {screen:'feed',main:true,navigation:false,forms:0,articles:1,buttons:0});
  await assert.rejects(visit(session,site,'__proto__',()=>{}));
  redirect = true;
  const retry = await launch();
  t.after(() => retry.browser.close());
  await prepare(retry,site);
  await assert.rejects(login(retry,site,account,()=>{}),/login_failed/);
  assert.deepEqual(requests.filter(r => r !== 'GET /favicon.ico'), ['GET /login','GET /login','POST /login','GET /switch-user',
    'GET /switch-user','GET /feed/local','GET /login','POST /login']);
});
