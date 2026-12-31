import { access, constants } from 'node:fs/promises';
import { helper, tokenStatus } from './access.mjs';
import { op, sites } from './policy.mjs';
import { launch, prepare } from './browser.mjs';
for (const [name, path] of Object.entries({op, helper})) {
  try { await access(path, constants.X_OK); console.log(name, 'executable'); }
  catch { console.log(name, 'missing'); process.exitCode = 1; }
}
const status = await tokenStatus();
if (status === 'configured') console.log('Keychain entry present. Run npm run vault:verify to validate its scope.');
else { console.log(status); process.exitCode = 1; }
for (const [name, site] of Object.entries(sites)) {
  let session;
  try {
    session = await launch();
    await prepare(session, site);
    console.log(name, 'public login form matched');
  } catch {
    console.log(name, session ? 'unreachable or form mismatch' : 'Chrome launch failed');
    process.exitCode = 1;
  } finally { await session?.browser.close(); }
}
