// Remove tracing flags before importing the browser or protocol libraries.
for (const key of Object.keys(process.env)) {
  if (/^(PW|DEBUG|NODE_DEBUG|OP_|PLAYWRIGHT)/.test(key)) delete process.env[key];
}
const { StdioServerTransport } = await import('@modelcontextprotocol/sdk/server/stdio.js');
const { Broker } = await import('./broker.mjs');

const { makeServer } = await import('./tools.mjs');
const broker = new Broker();
const server = makeServer(broker);

let shuttingDown = false;
async function shutdown() {
  if (shuttingDown) return;
  shuttingDown = true;
  setTimeout(() => process.exit(1), 4000).unref();
  await broker.close();
  process.exit(0);
}
for (const signal of ['SIGINT','SIGHUP','SIGTERM','uncaughtException','unhandledRejection'])
  process.once(signal, shutdown);
process.stdin.once('end', shutdown);
process.stdout.once('error', shutdown);
await server.connect(new StdioServerTransport());
