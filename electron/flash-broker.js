// Starts the flash-broker helper from the Electron main process (outside the Chromium plugin sandbox).
// With the sandbox on, the PPAPI plugin cannot spawn the Flash host, so the shim connects to this broker over
// 127.0.0.1:<port> (default 47625; see NOTES.md).  Usage in the main process, before loading pages:
//   const broker = require('./flash-broker').start(pluginPath);   // pluginPath = the Flash.plugin passed to --ppapi-flash-path
// The broker exits on its own when no client is connected for the whole session is over; we also kill it on quit.
const { spawn } = require('child_process'), path = require('path'), fs = require('fs');
function start(pluginPath, opts = {}) {
  const res = path.join(pluginPath, 'Contents', 'Resources');
  const bin = path.join(res, 'flash-broker'), hostDir = path.join(res, 'host', 'Flash Player.app', 'Contents', 'MacOS');
  if (!fs.existsSync(bin)) throw new Error('flash-broker not found in ' + res);
  const port = String(opts.port || process.env.FLASH_BROKER_PORT || 47625);
  // host dir via env (not argv) so the broker's command line never contains "Flash Player.app"
  const child = spawn(bin, [port], { env: Object.assign({}, process.env, { FLASH_HOST_DIR: hostDir }), stdio: opts.log ? ['ignore', fs.openSync(opts.log, 'a'), fs.openSync(opts.log, 'a')] : 'ignore' });
  child.on('exit', (c) => { if (opts.onExit) opts.onExit(c); });
  const stop = () => { try { child.kill(); } catch (e) {} };
  process.on('exit', stop); try { require('electron').app.on('will-quit', stop); } catch (e) {}
  return { child, stop, port: Number(port) };
}
module.exports = { start };
