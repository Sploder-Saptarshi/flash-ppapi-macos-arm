# Flash for Electron on Apple Silicon (unofficial)

A native **arm64** PPAPI Flash plugin for macOS, usable from **Electron 11.x** (the last Electron line that still ships Chromium's PPAPI support). No Rosetta, no emulator, no Ruffle: it runs Adobe's own arm64 *standalone* Flash Player (35.0.0.60) inside a thin PPAPI wrapper, so SWFs execute in the real Flash runtime.

> Unofficial and unaffiliated with Adobe. The build downloads Adobe's player from public archives (checksums are verified) and never redistributes it. Make sure your use of Flash Player complies with the license that applies to you.

## What works

- Rendering, mouse, keyboard, mouse wheel, right-click context menu, window resize
- `ExternalInterface` in both directions (tested with both AS2 and AS3 SWFs): `ExternalInterface.call`, `addCallback`, `embed.myFunction()` from page JS
- `LocalConnection` between several embeds on a page, and within one SWF
- `SharedObject` persistence (`~/Library/Preferences/Macromedia/Flash Player/#SharedObjects/...`)
- Networking from SWFs (HTTP/HTTPS, `URLLoader`, `Loader`, ...), with cookies synced with Electron's session (see below)
- Audio through CoreAudio, straight from the player
- Works with Chromium's plugin sandbox **on** (recommended) via a small helper process, or with `--no-sandbox`

Frame rate is close to the original player: ~45–59 fps on a 60 fps stage in our measurements.

## Requirements

- Apple Silicon Mac (built and tested on macOS 15 and 26), Xcode command line tools (`xcode-select --install`), `python3`, `curl`, `unzip`
- Electron **11.5.0 arm64** (`npm i electron@11.5.0`). Newer Electron versions removed PPAPI.

## Build

```bash
git clone <this repository> && cd <this repository>
tools/build.sh
```

This produces:

```
dist/Flash.plugin            the PPAPI plugin bundle (ad-hoc signed)
dist/electron/flash-broker.js    helper to start the sandbox broker
dist/electron/flash-cookies.js   cookie bridge between Electron and Flash
```

## Use in an Electron app

In the **main process**, before any window is created:

```js
const { app, BrowserWindow, session } = require('electron');
const path = require('path');

// Path to Flash.plugin. For a packaged app, copy it into your app's resources
// (e.g. electron-builder `extraResources`) and use process.resourcesPath.
const PLUGIN = app.isPackaged
  ? path.join(process.resourcesPath, 'Flash.plugin')
  : path.join(__dirname, 'dist', 'Flash.plugin');

// 1) Start the broker (lets Flash run with Chromium's sandbox enabled). It listens on 127.0.0.1:47625 only.
require('./dist/electron/flash-broker').start(PLUGIN);

// 2) Register the plugin. The version string is what pages see in navigator.plugins / SWFObject checks.
app.commandLine.appendSwitch('ppapi-flash-path', PLUGIN);
app.commandLine.appendSwitch('ppapi-flash-version', '32.0.0.465');

app.whenReady().then(() => {
  // 3) Optional: share cookies between Electron's session and Flash's own networking.
  require('./dist/electron/flash-cookies').attach(session.defaultSession);

  const win = new BrowserWindow({
    width: 1000, height: 700,
    webPreferences: { plugins: true },        // required for <embed>/<object> plugins
  });
  win.loadURL('https://example.com/page-with-flash');
});
```

Page content is normal HTML:

```html
<embed type="application/x-shockwave-flash" src="game.swf" width="800" height="600">
```

### Without the sandbox broker

You can skip step 1 and launch with `app.commandLine.appendSwitch('no-sandbox')`. The plugin then starts the player itself. This is simpler, but disables Chromium's sandbox for the whole app, so only do this for trusted content.

### Notes

- **One host process per `<embed>`**, so several Flash objects on a page are independent (as with the original plugin).
- **Cookies:** the player does its own networking. `flash-cookies.js` mirrors cookies both ways through JSON files in a temp directory (`FLASH_COOKIE_DIR`). Call `attach()` before loading pages.
- **Port:** set `FLASH_BROKER_PORT` (and the same value for the broker's `start(PLUGIN, { port })`) if 47625 is taken.
- **Signing/distribution:** the build is ad-hoc signed. If you ship a notarized app, re-sign `Flash.plugin` and everything under it (including `core.bundle`) with your Developer ID, (this has not been tested; the ad-hoc build is what we verified).
- **Debugging:** set `FLASH_TRACE=1` for host/ExternalInterface tracing and `SHIM_STDERR=1` to print plugin logs to stderr. With the sandbox on, host messages go to the broker's output (pass `{ log: '/path/broker.log' }` to `start`).

## How it works (short version)

1. `tools/macho_to_bundle.py` turns the standalone player's arm64 executable into a loadable `core.bundle` and applies a few binary patches (ExternalInterface plumbing, script-access check).
2. A small host app (`host/host.m`) loads the core, captures its OpenGL output and feeds input events back in.
3. The PPAPI shim (`plugin/shim.c`) is what Chromium loads. It talks to the host over shared memory and presents frames through `PPB_Graphics2D`.
4. `broker/broker.c` runs outside Chromium's sandbox and spawns hosts for the sandboxed plugin over loopback.

Details, reverse-engineering notes and test scripts are in [`NOTES.md`](NOTES.md) and `tests/`.

## Known limitations

- Only Electron 11.x (PPAPI) on arm64 macOS.
- Not yet compared side by side with the x86 Pepper plugin on real hardware: audio sync and exact frame pacing on a real display are unverified.
- Flash's older `ExternalInterface` XML call path is implemented but not exercised by any test.
- The right-click menu has been judged similar to the standalone player's by eye only; it is not guaranteed identical to the Pepper plugin's.
