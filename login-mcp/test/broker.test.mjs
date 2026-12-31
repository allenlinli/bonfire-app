import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { AccessFailure } from '../access.mjs';
import { Broker } from '../broker.mjs';
import { sites, selectLogin } from '../policy.mjs';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';

const fake = { user: 'example-user', password: 'placeholder-secret' };
function fixture(overrides = {}) {
  const browser = new EventEmitter();
  const events = [];
  browser.close = async () => { events.push('close'); browser.emit('disconnected'); };
  const broker = new Broker({
    launch: async () => ({browser}), prepare: async () => events.push('prepare'),
    requestLogin: async () => { events.push('approve','op'); return {approvedAt:Date.now(),account:fake}; },
    login: async () => events.push('login'), visit: async () => ({main:true}), ...overrides,
  });
  return {broker, events};
}
test('1Password item must match fixed title and exact origin, including port', () => {
  const record = { title: sites.bonfire.item, category: 'LOGIN',
    fields: [{ purpose: 'USERNAME', value: fake.user }, { purpose: 'PASSWORD', value: fake.password }],
    urls: [{href:'http://localhost:4088/login'}] };
  assert.deepEqual(selectLogin(record, sites.bonfire), fake);
  assert.throws(() => selectLogin({...record, title:'other'}, sites.bonfire));
  for (const href of ['http://localhost:4092','https://localhost:4088','http://localhost:4088@other.invalid/'])
    assert.throws(() => selectLogin({...record, urls:[{href}]}, sites.bonfire));
});
test('denial closes browser without reading vault', async () => {
  const {broker, events} = fixture({ requestLogin: async () => { throw new AccessFailure(3); } });
  assert.deepEqual(await broker.open('bonfire',1), {error:'approval_denied_or_unavailable'});
  assert.deepEqual(events, ['prepare','close']);
});
test('cancelling a pending login cannot resurrect the browser', async () => {
  const approval = Promise.withResolvers();
  const {broker, events} = fixture({ requestLogin: () => approval.promise });
  const open = broker.open('bonfire',1);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal((await broker.open('forums',10)).error, 'close_previous_grant');
  for (const action of ['screenshot','snapshot','click','navigate'])
    assert.deepEqual(await broker.action({action}),{error:'busy'});
  await broker.close();
  approval.resolve({approvedAt:Date.now(),account:fake});
  assert.equal((await open).error, 'cancelled_or_expired');
  assert.deepEqual(events, ['prepare','close']);
});
test('non-sliding expiration destroys the browser even while idle', async t => {
  t.mock.timers.enable({apis:['Date','setInterval'], now: 1000});
  const {broker,events} = fixture();
  const lease = await broker.open('forums',1);
  assert.equal(lease.state, 'active');
  t.mock.timers.tick(59000);
  await broker.visit('feed');
  assert.deepEqual(await broker.status(), lease);
  t.mock.timers.tick(1000);
  assert.deepEqual(events, ['prepare','approve','op','login','close']);
  assert.equal((await broker.visit('feed')).error,'no_active_grant');
  assert.deepEqual(await broker.action({action:'screenshot'}), {error:'no_active_grant'});
});
test('a visit that completes after revocation returns no page data', async () => {
  const pending = Promise.withResolvers();
  const {broker} = fixture({visit: () => pending.promise});
  await broker.open('forums',2);
  const request = broker.visit('settings');
  await broker.close();
  pending.resolve({main:true});
  assert.deepEqual(await request, {error:'page_unavailable_or_expired'});
});
test('SDK stdio discovery, invalid arguments, status and revocation', async () => {
  const client = new Client({name:'local-tests', version:'1'});
  await client.connect(new StdioClientTransport({command:process.execPath, args:['server.mjs']}));
  try {
    const {tools} = await client.listTools();
    assert.deepEqual(tools.map(t => t.name).sort(), ['browser_click','browser_fill','browser_navigate','browser_press','browser_screenshot','browser_snapshot','browser_view','browser_wait','login_close','login_open','login_status','login_visit']);
    const call = (name, args = {}) => client.callTool({name, arguments:args});
    for (const args of [{site:'forums',minutes:61},{site:'forums',minutes:0},{site:'forums',url:'https://other.invalid'}, {site:'__proto__'}])
      assert.equal((await call('login_open',args)).isError,true);
    for (const name of ['login_status','login_close'])
      assert.deepEqual(JSON.parse((await call(name)).content[0].text),{state:'closed'});
    assert.equal((await call('login_visit',{screen:'feed'})).isError,true);
  } finally { await client.close(); }
});
test('invalid site and duration never launch a browser, credential errors never reach caller', async () => {
  const {broker,events} = fixture({ requestLogin: async () => { throw Error(fake.password); } });
  for (const mins of [0,61,NaN,1.5]) assert.ok((await broker.open('bonfire',mins)).error);
  assert.ok((await broker.open('unknown',1)).error);
  assert.deepEqual(events, []);
  assert.deepEqual(await broker.open('bonfire',2), {error:'service_account_unavailable'});
  assert.deepEqual(events, ['prepare','close']);
});
test('independent stdio connections do not share an approval', async () => {
  const a = fixture(), b = fixture();
  await a.broker.open('bonfire', 15);
  assert.deepEqual(await b.broker.status(),{state:'closed'});
  assert.deepEqual(await b.broker.visit('feed'),{error:'no_active_grant'});
  await a.broker.close();
  assert.deepEqual(await a.broker.status(),{state:'closed'});
});
test('no vault fallback when scope, login or authentication checks fail', async () => {
  for (const [code, error] of [[4,'service_account_not_configured'],[5,'keychain_unavailable'],
    [6,'service_account_auth_failed'],[7,'service_account_vault_mismatch'],[8,'login_item_unavailable']]) {
    const {broker,events} = fixture({requestLogin: async () => {throw new AccessFailure(code);}});
    assert.deepEqual(await broker.open('bonfire', 1), {error});
    assert.deepEqual(events,['prepare','close']);
    assert.deepEqual(await broker.status(), {state:'closed'});
  }
});
test('vault request time counts against the approved window', async t => {
  t.mock.timers.enable({apis:['Date','setInterval'],now:1000});
  const {broker,events} = fixture({requestLogin: async () => {
    const approvedAt = Date.now();
    t.mock.timers.tick(60001);
    return {approvedAt, account:fake};
  }});
  assert.deepEqual(await broker.open('bonfire',1),{error:'cancelled_or_expired'});
  assert.deepEqual(events,['prepare','close']);
});
