const { app, BrowserWindow } = require('electron');
const path = require('path');
app.commandLine.appendSwitch('ppapi-flash-path', process.env.PLUGIN);
app.commandLine.appendSwitch('ppapi-flash-version', '32.0.0.465');
app.commandLine.appendSwitch('no-sandbox');
app.whenReady().then(() => {
  console.log('electron', process.versions.electron, 'chrome', process.versions.chrome, 'arch', process.arch);
  const w = new BrowserWindow({ width: 400, height: 300, show: true, webPreferences: { plugins: true } });
  w.loadURL('data:text/html,<embed type="application/x-shockwave-flash" src="about:blank" width="300" height="200">');
  setTimeout(() => app.quit(), Number(process.env.WAIT_MS || 12000));
});
