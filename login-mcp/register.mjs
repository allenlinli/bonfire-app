import { mkdir, readFile, writeFile, access } from 'node:fs/promises';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = fileURLToPath(new URL('.', import.meta.url));
const node = process.execPath;
await access(node);
const args = [resolve(dir, 'server.mjs')];
const codex = `[mcp_servers.bonfire_login]
command = ${JSON.stringify(node)}
args = ${JSON.stringify(args)}
tool_timeout_sec = 180
`;
const pi = JSON.stringify({
  mcpServers: {bonfire_login: {command:node,args,timeout:180}},
}, null, 2) + '\n';
for (const [path, content] of [['.codex/config.toml',codex], ['.pi/mcp.json',pi],
  ['.pi/mcp-adapter.json', JSON.stringify({mcpServers:{bonfire_login:{command:node,args,requestTimeoutMs:180000,lifecycle:'lazy-keep-alive'}}},null,2)+'\n']]) {
  const target = resolve(dir,'..',path);
  await mkdir(dirname(target), {recursive:true});
  try { await writeFile(target,content,{flag:'wx',mode:0o600}); }
  catch (e) {
    if (e.code !== 'EEXIST' || await readFile(target,'utf8') !== content) throw e;
  }
  console.log('Configured', path);
}
