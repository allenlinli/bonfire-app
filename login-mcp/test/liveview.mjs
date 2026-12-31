// Run separately with Elixir available. The production MCP has no test mode.
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import assert from 'node:assert/strict';
import { Broker } from '../broker.mjs';
import { sites } from '../policy.mjs';
import { makeServer } from '../tools.mjs';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { InMemoryTransport } from '@modelcontextprotocol/sdk/inMemory.js';

const app = spawn('elixir',['test/liveview.exs'], { stdio:['pipe','pipe','inherit'] });
const lines = createInterface({input:app.stdout});
const port = new Promise((resolve,reject) => {
  lines.on('line', line => { if (/^READY \d+$/.test(line)) resolve(Number(line.split(' ')[1])); });
  app.on('exit', () => reject(Error('Phoenix app exited')));
  app.on('error',reject);
});
let broker, client, server;
try {
  const origin = 'http://127.0.0.1:' + await port;
  broker = new Broker({
    sites: {bonfire:{ ...sites.bonfire, origin }},
    requestLogin: async () => ({approvedAt:Date.now(),account:{user:'test',password:'fake-only'}}),
  });
  server = makeServer(broker);
  client = new Client({name:'local-liveview-test',version:'1'});
  const [a,b] = InMemoryTransport.createLinkedPair();
  await Promise.all([server.connect(a), client.connect(b)]);
  const call = async (name,args={},expectError=false) => {
    const reply = await client.callTool({name,arguments:args});
    assert.equal(!!reply.isError,expectError, name + ': ' + reply.content[0]?.text?.slice(0,120));
    assert.equal(JSON.stringify(reply).includes('fake-only'),false);
    return reply.content[0].type === 'image' ? reply.content[0] : JSON.parse(reply.content[0].text);
  };
  await call('browser_screenshot',{},true);
  assert.equal((await call('login_open',{site:'bonfire',minutes:1})).state,'active');
  await call('browser_navigate',{path:'//localhost:4088'},true);
  await call('browser_navigate',{path:'/login'},true);
  await call('browser_navigate',{path:'/feed/local'});
  assert.equal((await call('browser_wait',{liveView:true})).liveViewConnected,true);
  console.log('PASS: real Phoenix LiveView connected via authenticated Chrome');
  await call('browser_click',{selector:'#up'});
  await call('browser_wait',{text:'Count 1'});
  await call('browser_fill',{selector:'#name',value:'Allen'});
  await call('browser_press',{selector:'#name',key:'Enter'});
  await call('browser_wait',{text:'Hello Allen'});
  const view = await call('browser_snapshot');
  assert.match(view.text,/Count 1/);
  assert.ok(view.controls.some(c=>c.selector==='#up'));
  await call('browser_view',{action:'resize',width:390,height:844});
  const shot = await call('browser_screenshot');
  assert.equal(shot.mimeType,'image/jpeg');
  assert.equal(Buffer.from(shot.data,'base64').readUInt16BE(0),0xffd8);
  console.log('PASS: phx-click, phx-submit, server patches, snapshot and mobile JPEG through MCP');
  await call('login_close');
  await call('browser_screenshot',{},true);
  console.log('PASS: no screenshot access before login or after revoke');
} finally {
  await broker?.close();
  await client?.close();
  await server?.close();
  app.stdin.end('\n');
}
