const { app, BrowserWindow } = require('electron');
const fs = require('fs');
let cookies = null;
if (process.env.AUTOBROKER) require('./flash-broker').start(process.env.PLUGIN, { log: process.env.BROKER_LOG });
app.commandLine.appendSwitch('ppapi-flash-path', process.env.PLUGIN);
app.commandLine.appendSwitch('ppapi-flash-version', process.env.FLASH_VER || '32.0.0.465');
if (process.env.SANDBOX !== '1') app.commandLine.appendSwitch('no-sandbox');
for (const f of (process.env.EL_FLAGS || '').split(/\s+/).filter(Boolean)) { const [k, v] = f.replace(/^--/, '').split('='); app.commandLine.appendSwitch(k, v); }
app.whenReady().then(() => {
  if (process.env.FLASH_COOKIES) cookies = require('./flash-cookies').attach(require('electron').session.defaultSession);
  console.log('electron', process.versions.electron, 'chrome', process.versions.chrome, 'arch', process.arch);
  const w = new BrowserWindow({ width: Number(process.env.W || 1000), height: Number(process.env.H || 700), show: true, webPreferences: { plugins: true } });
  w.webContents.on('console-message', (e, l, m) => console.log('[page]', m));
  const p = process.env.PAGE;
  if (process.env.SET_COOKIE) {  // COOKIE_TEST: pre-existing HttpOnly session cookie in Chromium's jar
    require('electron').session.defaultSession.cookies.set({ url: 'http://127.0.0.1:8099/', name: 'sid', value: 'electron123', httpOnly: true }).then(() => cookies && cookies.push());
  }
  if (/^https?:/.test(p)) w.loadURL(p); else w.loadFile(p);
  if (process.env.CTRL) {
    const wc = w.webContents, at = (ms, f) => setTimeout(f, ms);
    const key = (t, k) => wc.sendInputEvent({ type: t, keyCode: k });
    at(9000, () => { wc.sendInputEvent({ type: 'mouseMove', x: 250, y: 200 }); wc.sendInputEvent({ type: 'mouseDown', x: 250, y: 200, button: 'left', clickCount: 1 }); });
    at(11000, () => wc.sendInputEvent({ type: 'mouseUp', x: 250, y: 200, button: 'left', clickCount: 1 }));
    at(12000, () => { key('keyDown', 'Right'); const iv = setInterval(() => key('keyDown', 'Right'), 33); at(2900, () => clearInterval(iv)); }); /* autorepeat like a real keyboard */
    at(13000, () => key('keyDown', 'Space'));
    at(15000, () => { key('keyUp', 'Right'); key('keyUp', 'Space'); });
  }
  if (process.env.WHEEL) {
    const wc = w.webContents;
    setTimeout(() => { for (let i = 0; i < 8; i++) setTimeout(() => { wc.sendInputEvent({ type: 'mouseMove', x: 500, y: 350 }); wc.sendInputEvent({ type: 'mouseWheel', x: 500, y: 350, deltaX: 0, deltaY: -120, canScroll: true }); }, i * 150); wc.executeJavaScript("(function(){var e=document.querySelector('embed,object'); console.log('DIRECT el='+(e&&e.outerHTML.slice(0,160))+' type='+(e&&typeof e.scrollEvent)); try{ if(e&&e.scrollEvent) console.log('DIRECT result='+e.scrollEvent(-1)); }catch(x){console.log('DIRECT err '+x)} })()").catch(() => {}); wc.executeJavaScript("window.dispatchEvent(new Event('scroll')); document.dispatchEvent(new WheelEvent('wheel',{deltaY:100}))").catch(() => {}); }, Number(process.env.WHEEL));
  }
  const wait = Number(process.env.WAIT_MS || 12000);
  setTimeout(async () => {
    try { fs.writeFileSync(process.env.DOM_OUT || '/tmp/dom.html', await w.webContents.executeJavaScript('document.documentElement.outerHTML')); } catch (e) { console.log('dom err', e); }
  }, wait - 1500);
  setTimeout(async () => { if (process.env.SET_COOKIE) console.log('[cookies] electron jar:', JSON.stringify((await require('electron').session.defaultSession.cookies.get({})).map(c => c.name + '=' + c.value))); app.quit(); }, wait);
});
