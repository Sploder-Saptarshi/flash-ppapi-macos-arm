const { app, BrowserWindow } = require('electron');
const fs = require('fs');
app.commandLine.appendSwitch('ppapi-flash-path', process.env.PLUGIN);
app.commandLine.appendSwitch('ppapi-flash-version', '32.0.0.465');
app.commandLine.appendSwitch('no-sandbox');
app.whenReady().then(() => {
  console.log('electron', process.versions.electron, 'chrome', process.versions.chrome, 'arch', process.arch);
  const w = new BrowserWindow({ width: Number(process.env.W || 1000), height: Number(process.env.H || 700), show: true, webPreferences: { plugins: true } });
  w.webContents.on('console-message', (e, l, m) => console.log('[page]', m));
  const p = process.env.PAGE;
  if (/^https?:/.test(p)) w.loadURL(p); else w.loadFile(p);
  const wait = Number(process.env.WAIT_MS || 12000);
  setTimeout(async () => {
    try { fs.writeFileSync(process.env.DOM_OUT || '/tmp/dom.html', await w.webContents.executeJavaScript('document.documentElement.outerHTML')); } catch (e) { console.log('dom err', e); }
  }, wait - 1500);
  setTimeout(() => app.quit(), wait);
});
