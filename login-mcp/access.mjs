import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { homedir, userInfo } from 'node:os';
import { fileURLToPath } from 'node:url';
import { selectLogin } from './policy.mjs';

const run = promisify(execFile);
// No command in this module uses the desktop account or an inherited OP_* variable.
export const helper = fileURLToPath(new URL('./bin/approve', import.meta.url));
export const env = {
  HOME: homedir(), USER: userInfo().username, PATH: '/usr/bin:/bin:/usr/sbin:/sbin',
  LANG: 'en_US.UTF-8', ...(process.env.TMPDIR && { TMPDIR: process.env.TMPDIR }),
};
const reasons = new Map([
  [3,'approval_denied_or_unavailable'], [4,'service_account_not_configured'],
  [5,'keychain_unavailable'], [6,'service_account_auth_failed'],
  [7,'service_account_vault_mismatch'], [8,'login_item_unavailable'],
]);

export class AccessFailure extends Error {
  constructor(code) { super(reasons.get(code) ?? 'service_account_unavailable'); }
}
export async function requestLogin(site, minutes, signal) {
  let stdout;
  try {
    ({stdout} = await run(helper, ['login',site.origin,site.item,String(minutes)],
      {env, timeout:120000, signal, maxBuffer:256*1024}));
  } catch (e) { throw new AccessFailure(e.code); }
  try {
    const record = JSON.parse(stdout);
    return {approvedAt:record.approvedAt, account:selectLogin(record, site)};
  } catch { throw new AccessFailure(8); }
}

export async function tokenStatus() {
  try {
    await run(helper,['status'],{env,timeout:5000});
    return 'configured';
  } catch (e) { return new AccessFailure(e.code).message; }
}
