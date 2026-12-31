import { interact, safePage } from './interactive.mjs';
import { sites, maxMinutes } from './policy.mjs';
import { requestLogin, AccessFailure } from './access.mjs';
import { launch, prepare, login, visit } from './browser.mjs';

const fail = code => ({ error: code });

export class Broker {
  #current;
  #busy = false;
  #deps;
  constructor(deps = {}) {
    this.#deps = { requestLogin, launch, prepare, login, visit, sites, ...deps };
  }
  #valid(grant) {
    return this.#current === grant && !grant.stop.signal.aborted &&
      (!grant.deadline || (Date.now() < grant.deadline && performance.now() < grant.monotonic));
  }
  #check(grant) {
    if (!this.#valid(grant)) throw Error('expired');
  }
  async close() {
    const grant = this.#current;
    this.#current = undefined;
    if (grant) {
      clearInterval(grant.timer);
      grant.stop.abort();
      await grant.session?.browser.close().catch(() => {});
    }
    return { state: 'closed' };
  }
  async status() {
    const g = this.#current;
    if (!g) return { state: 'closed' };
    if (!this.#valid(g)) return this.close();
    return { site: g.site, state: g.active ? 'active' : 'pending',
      ...(g.deadline && { expiresAt: new Date(g.deadline).toISOString() }) };
  }
  async open(site, minutes, signal) {
    if (!Object.hasOwn(sites, site) || !Number.isInteger(minutes) || minutes < 1 || minutes > maxMinutes)
      return fail('invalid_policy');
    if (this.#busy || this.#current) return fail('close_previous_grant');
    this.#busy = true;
    const g = this.#current = { site, stop: new AbortController() };
    const policy = this.#deps.sites[site];
    const check = () => this.#check(g);
    const cancel = () => { if (this.#current === g) void this.close(); };
    signal?.addEventListener('abort', cancel, { once: true });
    let stage = 'browser_unavailable';
    try {
      signal?.throwIfAborted();
      g.session = await this.#deps.launch();
      if (!this.#valid(g)) {
        await g.session.browser.close();
        return fail('cancelled');
      }
      g.session.browser.once('disconnected', cancel);
      stage = 'unexpected_login_page';
      await this.#deps.prepare(g.session, policy);
      check();
      stage = 'service_account_unavailable';
      const started = Date.now();
      const {account, approvedAt} = await this.#deps.requestLogin(policy, minutes, g.stop.signal);
      check();
      const now = Date.now();
      if (!Number.isSafeInteger(approvedAt) || approvedAt < started || approvedAt > now)
        throw Error('invalid_approval_time');
      g.deadline = approvedAt + minutes * 60000;
      g.monotonic = performance.now() + (g.deadline - now);
      stage = 'cancelled_or_expired';
      check();
      g.timer = setInterval(() => { if (!this.#valid(g)) cancel(); }, 250);
      stage = 'sign_in_not_verified';
      await this.#deps.login(g.session, policy, account, check);
      check();
      g.active = true;
      return this.status();
    } catch (err) {
      if (g !== this.#current) return fail('cancelled_or_expired');
      await this.close();
      return fail(err instanceof AccessFailure ? err.message : stage);
    } finally {
      signal?.removeEventListener('abort', cancel);
      this.#busy = false;
    }
  }
  visit(screen, signal) {
    return this.#operate(screen, signal, false);
  }
  action(args, signal) {
    return this.#operate(args, signal, true);
  }
  async #operate(args, signal, interactive) {
    if (this.#busy) return fail('busy');
    const g = this.#current;
    if (!g?.active || !this.#valid(g)) {
      await this.close();
      return fail('no_active_grant');
    }
    this.#busy = true;
    const cancel = () => { if (g === this.#current) void this.close(); };
    signal?.addEventListener('abort', cancel, { once: true });
    try {
      signal?.throwIfAborted();
      const fn = interactive ? interact : this.#deps.visit;
      const summary = await fn(g.session, this.#deps.sites[g.site], args, () => this.#check(g));
      if (interactive) await safePage(g.session, this.#deps.sites[g.site]);
      this.#check(g);
      return summary;
    } catch (err) {
      // A missing control should not force another approval. Never forward a raw
      // browser error: it may contain page text or request details.
      if (interactive && this.#valid(g) && await safePage(g.session,this.#deps.sites[g.site]).catch(() => false)) {
        if (this.#valid(g)) return fail(err.name === 'TimeoutError' ? 'action_timed_out' :
          err.message === 'invalid_path' ? 'invalid_path' : 'action_failed_check_target');
      }
      if (g === this.#current) await this.close();
      return fail('page_unavailable_or_expired');
    } finally {
      signal?.removeEventListener('abort', cancel);
      this.#busy = false;
    }
  }
}
