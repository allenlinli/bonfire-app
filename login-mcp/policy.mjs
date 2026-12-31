import { userInfo } from "node:os";
import { existsSync } from "node:fs";
// Operator-owned profiles. MCP requests cannot override any of these settings.
export function localSite({port, item, loginPath = '/login', form = '#login-form',
  username = 'login_fields[email_or_username]', password = 'login_fields[password]',
  csrf = '_csrf_token', protectedPath = '/switch-user', marker = 'main#switch-user', pages}) {
  const paths = [loginPath, protectedPath, ...Object.values(pages)];
  if (!Number.isInteger(port) || port < 1024 || port > 65535 ||
      !/^[A-Za-z0-9 -]{1,64}$/.test(item) || !marker ||
      !paths.every(p => /^\/[a-zA-Z0-9_/-]*$/.test(p) && !p.includes('//')) ||
      ![username,password,csrf].every(n => /^[a-zA-Z0-9_[\]-]+$/.test(n)) ||
      new Set([username,password,csrf]).size !== 3)
    throw Error('invalid_local_profile');
  return Object.freeze({
    origin: 'http://localhost:' + port, item, loginPath, form, username, password, csrf,
    protectedPath, marker, pages: Object.freeze({...pages}),
  });
}
const pages = {
  feed: '/feed/local', notifications: '/notifications', settings: '/settings', profiles: '/switch-user',
};
export const sites = Object.freeze({
  bonfire: localSite({ port:4088, item:'Bonfire Local 4088', pages }),
  forums: localSite({ port:4092, item:'Bonfire Local 4092', pages:{...pages, forums:'/forums'} }),
});
export const screens = [...new Set(Object.values(sites).flatMap(s => Object.keys(s.pages)))];
export const maxMinutes = 60;
export const op = ["/etc/profiles/per-user/" + userInfo().username + "/bin/op", "/opt/homebrew/bin/op", "/usr/local/bin/op"].find(existsSync) ?? "/usr/local/bin/op";

export function selectLogin(record, site) {
  if (record?.category !== 'LOGIN' || record.title !== site.item ||
      !record.urls?.some(({href}) => [site.origin, site.origin + '/', site.origin + site.loginPath].includes(href)))
    throw Error('item_mismatch');
  const field = (purpose) => {
    const values = record.fields.filter(f => f.purpose === purpose);
    if (values.length !== 1 || typeof values[0].value !== 'string' || !values[0].value)
      throw Error('field_missing');
    return values[0].value;
  };
  return { user: field('USERNAME'), password: field('PASSWORD') };
}
