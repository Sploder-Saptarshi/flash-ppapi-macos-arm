// Cookie bridge between an Electron session and the Flash host processes.
// The native Flash core does its own networking (NSURLSession) with its own cookie jar, so cookies are mirrored
// through two JSON files in FLASH_COOKIE_DIR (set by attach(); inherited by the plugin and the host):
//   to_flash.json   Electron session -> Flash   (all cookies, rewritten on every change)
//   from_flash.json Flash -> Electron session   (cookies Flash received/changed, e.g. Set-Cookie from SWF requests)
// Usage (main process, before loading pages):  require('./flash-cookies').attach(session.defaultSession)
const fs = require('fs'), os = require('os'), path = require('path');
function attach(ses, dir) {
  dir = dir || process.env.FLASH_COOKIE_DIR || fs.mkdtempSync(path.join(os.tmpdir(), 'flash-cookies-'));
  fs.mkdirSync(dir, { recursive: true }); process.env.FLASH_COOKIE_DIR = dir;
  const toF = path.join(dir, 'to_flash.json'), fromF = path.join(dir, 'from_flash.json');
  let lastOut = '', pushing = false, lastIn = 0;
  const push = async () => {
    if (pushing) return; pushing = true;
    try {
      const cs = (await ses.cookies.get({})).map(c => ({ name: c.name, value: c.value, domain: c.domain, path: c.path, secure: !!c.secure, httpOnly: !!c.httpOnly, hostOnly: !!c.hostOnly, expires: c.expirationDate || 0 }));
      const js = JSON.stringify(cs);
      if (js !== lastOut) { lastOut = js; fs.writeFileSync(toF + '.tmp', js); fs.renameSync(toF + '.tmp', toF); }
    } finally { pushing = false; }
  };
  const pull = async () => {
    let st; try { st = fs.statSync(fromF); } catch (e) { return; }
    if (st.mtimeMs === lastIn) return; lastIn = st.mtimeMs;
    let cs; try { cs = JSON.parse(fs.readFileSync(fromF, 'utf8')); } catch (e) { return; }
    for (const c of cs) {
      const host = c.domain.replace(/^\./, '');
      try { await ses.cookies.set({ url: (c.secure ? 'https://' : 'http://') + host + (c.path || '/'), name: c.name, value: c.value, domain: c.hostOnly ? undefined : c.domain, path: c.path || '/', secure: c.secure, httpOnly: c.httpOnly, expirationDate: c.expires > 0 ? c.expires : undefined }); } catch (e) { console.log('[flash-cookies] set failed', c.name, e.message); }
    }
    push();
  };
  ses.cookies.on('changed', push);
  const iv = setInterval(pull, 300); push();
  return { dir, push, pull, stop() { clearInterval(iv); } };
}
module.exports = { attach };
