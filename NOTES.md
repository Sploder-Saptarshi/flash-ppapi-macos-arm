# Findings (verified, 2026-12-17)

## Infrastructure
- GitHub-hosted Apple Silicon runners work from this repo: labels `macos-26` (also `macos-latest`) and `macos-15`
  (per actions/runner-images README). `macos-14` is no longer a valid label here.
- Action versions in use (latest tags at the time): actions/checkout v7, actions/upload-artifact v7, mxschmitt/action-tmate v3.24.
- `workflow_dispatch` with `tmate=true` opens an SSH session, but only if the workflow exists on the default branch.
  This dev container only has an HTTPS proxy, so the loop used so far is push -> CI -> download artifacts via `gh api`.

## Inputs (from shockpkg/packages, sha256 pinned in tools/fetch.sh)
- arm64 standalone: flash-player-35.0.0.60-mac-x86_64-arm64-sa-2023-09-23 (universal, ad-hoc signed, MH_EXECUTE, PIE).
- x86_64-only Pepper plugin: 32.0.0.465 (`tools/extract_ppapi.py` unpacks PepperFlashPlayer.plugin.lzma -> Mach-O bundle,
  exports PPP_InitializeModule / PPP_GetInterface / PPP_ShutdownModule / PPP_InitializeBroker).
- Required PPB interfaces are listed in the plugin's manifest.json (Graphics2D/3D, ImageData, URLLoader, Audio, Flash_*, ...).

## Key facts
- The arm64 35.0.0.60 standalone contains NO PPAPI/NPAPI/Pepper strings or entry points. It is a monolithic app
  (AppKit/OpenGL/CoreAudio), so there is nothing to "flip on" by patching.
- No arm64 Pepper Flash exists from Adobe. Binary-translating the x86_64 plugin would be Rosetta-like, which is excluded.

## Viable architecture (native arm64, no Rosetta, no Ruffle)
1. Convert the arm64 standalone Mach-O (MH_EXECUTE) into a loadable dylib/bundle (MH_BUNDLE/DYLIB) by binary patching:
   rewrite header filetype, drop LC_MAIN/PAGEZERO constraints, add exports, fix up rebase/bind info and relocate its
   `main`/NSApplication startup so it can be driven by a host.
2. Write an arm64 PPAPI shim plugin (PPP_* exports) that loads the converted core and bridges the standalone's
   platform layer (window/NSView, GL, audio, URL loading, input) onto PPB_Instance / Graphics2D|3D / URLLoader / InputEvent.
3. Load the shim in an arm64 Electron build that still supports PPAPI (Chromium removed PPAPI; needs an old Electron/Chromium
   with the pepper plugin loader, or a custom host implementing the PPB side).
Each step is substantial reverse-engineering work; step 1 is the first CI-testable milestone.

## Milestone 1 (verified in CI run 50135912999): standalone -> loadable arm64 bundle
`tools/macho_to_bundle.py` (lief) thins the arm64 slice, sets MH_BUNDLE, clears PIE, removes LC_MAIN, LC_LOAD_DYLINKER and the
old signature. After `codesign -s -`, `tests/loadtest.c` (`dlopen` + `dlsym("main")`) succeeds on macos-15 and macos-26 arm64 runners.
So the 35.0.0.60 core can live inside a host process. Next: drive `main` / its NSApplication + window setup from a host,
find the hook points (window/NSView creation, GL context, audio, networking, SWF loading) and replace them with PPB-backed shims.

## Warm macOS worker (use this instead of cold CI runs)
- Start/restart: `date > .worker/start`, commit, push -> workflow `warm-worker` (macos-26, ~5.5h, exits after 50 min idle).
  One-time setup (lief venv, Flash downloads in `work/`) is paid once.
- Run a task: `tools/wq.sh '<shell commands>'` or `tools/wq.sh -f script.sh` (WAIT=secs). It commits the script to
  `.worker/queue/`, the worker runs it and pushes `.worker/results/<id>.log`, `.done` (exit code) and `<id>.files/` ($OUT).
  Measured round trip: ~6-10 s.
- Relaunching cancels the previous worker run (concurrency group), which shows up as a "cancelled" run.

## Milestone 2 (verified on warm worker, macos-26.7.3 arm64): Electron host loads a native arm64 PPAPI plugin
`tests/electron_stub.sh`: Electron 11.5.0 (Chromium 87.0.4280.141, arch arm64 - the last Electron line with
`--ppapi-flash-path`, first with darwin-arm64) loaded `tests/stub/ppapi_stub.c` built `-arch arm64 -bundle` as a `.plugin`
bundle. The log shows PPP_InitializeModule, the browser offering PPB_Core/Instance/Var/Graphics2D/URLLoader, and
PPP_GetInterface("PPP_Instance;1.1") being queried. `--no-sandbox` was used for the test.
Remaining: replace the stub with the real shim hosting the converted standalone core (milestone 1).

## Milestone 3: hosted core renders (verified on macos-26 arm64)
The converted core.bundle, called via `main()` from a host executable placed at
`Flash Player.app/Contents/MacOS/Flash Player` (original Info.plist/nib/resources kept),
opens the window and renders the SWF (red 400x300) exactly like the shipped app
(`tests/inapp.sh`, screenshot in .worker/results/20261217-192318-27686.files/hosted.png).
Outside a bundle (plain `runcore`) no window appears: mainBundle context is required.
Next: PPAPI shim that is the .plugin's executable, hosts the core in-process, redirects the
FP_FPContentView GL surface to a shared IOSurface/PBO readback feeding PPB_Graphics2D/3D.

## Milestone 4: end-to-end Pepper plugin (verified, macos-26 arm64 runner)
`tests/electron_shim.sh` builds `Flash.plugin` (plugin/shim.c = PPP_* shim; host/host.m = child host that loads the
converted core and hooks `-[NSOpenGLContext flushBuffer]` to glReadPixels into shared memory, shared/frame.h).
Electron 11.5.0 arm64 `--ppapi-flash-path` loads it, shim spawns the hosted native arm64 core, frames are copied
to PPB_ImageData -> PPB_Graphics2D. Static red SWF and animated SWF (tools/mkswf_anim.py) display in the Electron page.
Headers: third_party/ppapi (Chromium 87.0.4280.141 ppapi/c).
Perf on the headless runner (software GL, ~20 rAF/s ceiling for plain Chromium): core flush 49/s standalone-equivalent,
~10-14 frames/s delivered through Graphics2D, i.e. limited by Chromium's compositor here, not by the core
(tests/bench.sh). Needs a real-GPU machine for a true parity number.
TODO: input events (PPP_InputEvent -> NSEvent injection in host), PPB_URLLoader for http SWFs, resize, sandbox.

## Milestone 5 – input (mouse, keyboard, wheel)
Electron -> `PPP_InputEvent` -> shm ring -> host timer -> core.  Findings (found by disassembling the core, `otool -tvV`):
* `FP_FPWindow -sendEvent:` hands left-click events to `NSWindow`, which drops synthetic clicks in a headless app: the host calls
  `-[FP_FPWindow mouseDown:/mouseUp:/mouseDragged:/rightMouse*]` directly.
* `-[FP_FPContentView keyDown:]` goes through `interpretKeyEvents:` (text input system) which does nothing headless: the host calls
  `-sendFlashKey:keyCode:modifiers:(char, macKeyCode, NSEventModifierFlags)` directly; key-up uses `keyUp:`.
* The host reports `NSWindow.isKeyWindow` / `NSApplication.isActive` as YES and must NOT set `ignoresMouseEvents`.
* Synthetic Electron `keyDown` arrives as `PP_INPUTEVENT_TYPE_KEYDOWN` (real keyboards: RAWKEYDOWN + CHAR): the shim accepts either once per press.
* Verified with tools/mkswf_ctrl.py (`tests/ctrl.sh`): mouse follow, mouse down/up (red/green), arrow keys (Key listener and Key.isDown with autorepeat).

## Milestone 6 – cookies (`electron/flash-cookies.js` + host `ck_*`)
The core networks with its own NSURLSession, so Chromium's jar is mirrored through JSON files in `FLASH_COOKIE_DIR`
(`to_flash.json` Electron->Flash incl. HttpOnly, `from_flash.json` Flash->Electron, 250 ms / 300 ms polling).
Usage: `require('./flash-cookies').attach(session.defaultSession)` in the main process before loading pages (sets FLASH_COOKIE_DIR, inherited by plugin+host).
Verified with tests/cookies.sh (tests/cookie_server.py + tools/mkswf_cookie.py): the SWF's own requests carry an HttpOnly Chromium cookie
and a `Set-Cookie` answered to the SWF appears in Chromium's jar.

## Milestone 7 – Sploder (tests/sploder.sh)
play.php?s=113_1645 (game2.swf + contest.swf + events7.swf) and make/ppg.php (creator5_b22.swf + TextureGenBridge.swf) load and show the game / the Physics Puzzle Maker welcome dialog with cookies bridged (PHPSESSID exported).

## Known differences from the x86_64 Pepper Flash (not yet done)
* (ExternalInterface / JS<->AS scripting is now implemented, see below.)
* `PPB_URLLoader` based loads (the core loads http(s)/file URLs itself; a .swf opened as top-level document works via DidCreate src or `HandleDocumentLoad`, tests/doc.sh), `PPB_Flash_*` interfaces (clipboard, fullscreen, context menu, settings dialog).
* Plugin-view resize IS propagated (shim `want_w/want_h` in shm -> host `setContentSize:`; verified by tests/resize.sh: core re-renders scaled to the new size). Frames are copied (glReadPixels -> shm -> ImageData), so speed depends on GPU readback: parity with the standalone's frame rate is not achieved on the software-GL CI runner (needs real GPU hardware; next step PBO/IOSurface).
* Audio goes straight to CoreAudio from the host process (not routed through Chromium).
* Runs with `--no-sandbox` (host is spawned from the plugin).

## ExternalInterface probe (historical; now implemented, see below)
`core.bundle` carries the AS-side ExternalInterface machinery (`__flash__toXML`,
`_initJS/_addCallback/_evalJS/_callOut`, `ExternalInterfaceGlobalData`) but exports no
symbols and has no ObjC selectors or string xrefs for the native `_callOut`/`_evalJS`
handlers: they are bound through AVM native-method tables (slot/thunk based), so
hooking them needs Ghidra-level analysis of those tables. The standalone player has no
JS host, so `ExternalInterface.call` currently yields null. Remaining parity gap.

## Speed analysis (why core runs faster than delivered frames)
Instrumented the shim (`FPS` log: per-frame image create / copy / Flush-completion latency).
On the headless CI runner: create+copy ≈ 0.1 ms (negligible), but `Graphics2D::Flush`
completion latency is 50–90 ms because Chromium's software display link ticks ≈ 20 Hz
there; only one Flush is in flight, so delivered fps = 1/latency ≈ 11–14 while the core
(separate process, free-running) renders ≈ 50 fps and the shim drops superseded frames.
With `--disable-gpu-vsync --disable-frame-rate-limit` latency falls to ≈ 2 ms and delivered
rises to 25–40 fps (core ≈ 50–56). On real hardware the Flush completes at the display's
vsync (≈ 16 ms), i.e. ≈ 60 fps. Shim changes: reuse one ImageData + PaintImageData
(`SHIM_MODE=1`, default; 0 = old ReplaceContents path), and deliver the pending frame
from the Flush-complete callback instead of waiting for the 4 ms poll tick.
Reproduce: `tests/speed.sh` (EL_FLAGS env passes Chromium switches to tests/electron/main.js).

### ExternalInterface Ghidra findings (still open)
- Ghidra 12.2 headless project built on the worker (`tools/ghidra_import.sh`, scripts in `tools/ghidra/`; ~10 min analysis; don't `pkill -f "Flash Player.app"` while it runs).
- The `_initJS/_objectID/_addCallback/_evalJS/_callOut/_toXML/_argumentsToXML` strings live in `__TEXT,__cstring` as the constant pool of an embedded compiled AS2 `ExternalInterface` class (list string `8_initJS,8_objectID,...`); neither Ghidra xrefs nor a raw pointer scan (`tools/ptrscan.py`) finds code that references them, so the AS2 natives are bound by table index (ASnative), not by name. The AS3 `flash.external` ABC isn't present as plain strings (not in file in cleartext).
- Runtime probe (`tests/ei.sh`, `tools/mkswf_ei.py`): in the arm64 standalone core `ExternalInterface.available` is false and `call()` returns nothing (square stays red) — no JS host is registered. Next step would be locating the CorePlayer flag/handlers dynamically (lldb breakpoints on the ASnative dispatcher) and patching them to marshal over shm to the shim (PPB_Instance_Private/PPB_Var).

## Sandbox + flash-broker (no --no-sandbox)
Chromium's PPAPI sandbox denies file/shm/unix-socket/mach/posix_spawn in the plugin
process, but PPB_TCPSocket_Private works. So the shim falls back (spawn rc!=0, or
`FLASH_FORCE_BROKER`) to a loopback TCP link (127.0.0.1:`FLASH_BROKER_PORT`, default 47625)
to `flash-broker` (broker/broker.c), started outside the sandbox with
`FLASH_HOST_DIR=<dir containing Flash Player.app>`. Protocol: 8-byte header + payload;
M_HELLO=1 {w,h,urlLen,cookieDirLen,url,cookies}, M_INPUT=2 (InEv), M_RESIZE=3,
M_FRAME=10 {w,h,top-down BGRA}. Broker spawns the host, bridges shm<->TCP, latest-frame
semantics, kills host on disconnect. Verified (tests/sandbox.sh, tests/sandbox_ctrl.sh):
rendering works with sandbox ON; mouse-down marker appears; input events reach host.
Test envs: SANDBOX=1 (keep sandbox), BROKER=1 (start broker). Loopback only.

### ExternalInterface: AS2 bootstrap found (tools/as2dis.py)
The player's global AS2 bootstrap is plain bytecode in core.bundle: ActionConstantPool at file
0x9531a2 (572 strings), code from 0x9558b0 (disassemble: dump bytes via tools/dump_as2.sh,
`python3 -I tools/as2dis.py <b64>`). It binds ExternalInterface with
`ASSetNative(flash.external.ExternalInterface, 14, "8_initJS,8_objectID,8_addCallback,8_evalJS,8_callOut,...")`
(natives class 14, idx 0..8) and `ASSetNativeAccessor(..., 14, "8available", 100)`, i.e.
`available` = native (14,100); `addCallback()` bails when `available` is false. So the missing
piece is the C++ native table entries for class 14 (stubbed/false in the standalone). Next: locate
the (class,idx)->fn dispatch for ASnative (runtime lldb bp on ASnative(14,100) via a probe SWF),
then hook 14,100 (true), 14,1 (objectID), 14,2 addCallback, 14,4 callOut(xml)->xml and call
`_callIn` for host->AS calls. Sandbox ON + broker (loopback) verified for Sploder play/ppg + cookies.

### Sploder uses ExternalInterface (FFDec 26.6.0 on the worker, tools/ffdec_sploder.sh)
creator5_b22.swf (ppg editor: ScrollHelper, Creator.endCreatorTest) and TextureGenBridge.swf call
`ExternalInterface.available/addCallback/call/objectID`; contest/events7/game2 do not. It is
guarded by `available`, so the editor runs but without JS<->AS features.

## ExternalInterface (native, no Rosetta) — implemented

Core (Ghidra vmaddrs, base 0x100000000) is patched by `tools/macho_to_bundle.py` at conversion time:
- Class 14 native dispatcher `FUN_1000acbc0` (ASnative table 0x100a69b48): 0 `_initJS`, 2 `_addCallback`, 3 `_evalJS` (→ browser-eval stub `FUN_10043aff4`), 4 `_callOut` (host vtable +0x440), `available` accessor (default case).
- `available` → true (`mov w1,#1` @0x1000acc8c).
- Script-access gate `FUN_100377820` (page-domain/sandbox check, always false for standalone) bypassed at its EI call sites (`mov x0,#1`), plus wrapper `FUN_1000ad588`.
- Hooks via a 32-byte-stride trampoline cave at 0x100002000 (zero slack after load commands) jumping through pointers stored by the host into unused zero-fill at 0x100b76000: evalJS stub, callOut call-site (0x1000accf0), addCallback notify (0x1000ad618, passes player/node).
- Host (`host/host.m`): hooks block on `shm->ei` (EiBox) until the plugin answers; page→AS calls are run on the core thread (flush hook / while waiting) by walking the AS2 callback list (`FUN_10037b82c(player)+0x10`, next +0x58, name +0x40) and calling node vtable[3](node, xml, node).
- Shim: EVAL → `PPB_Instance_Private::ExecuteScript`; ADDCB → defines `__flash__addCallback` and installs `embed[name]` that calls `embed.CallFunction(xml)` (scriptable instance object from `PPP_Instance_Private::GetInstanceObject`, `PPB_Var_Deprecated` + `PPP_Class_Deprecated`). Direct mode polls shm; broker mode forwards M_EI_REQ/RSP/IN/INRSP (20–23) and uses `PPB_Flash_MessageLoop` for the synchronous page→AS call.
- Verified on the Apple Silicon runner (Electron 11.5.0 arm64): `tests/ei.sh` (direct) and `tests/ei_sandbox.sh` (Chromium sandbox + autostarted broker): `ExternalInterface.call("hello",42)` → page returns 43; `addCallback("fromJS")` → `embed.fromJS(7)` returns 14.
- `_objectID` and the AS3 path are now implemented (sections below); `callOut` XML (EI_INVOKE in the shim) is implemented but no probe SWF has hit it yet.

### Top-level .swf document (checked)
Opening a .swf directly in Electron 11 creates the instance via DidCreate (src = the file) and the shim plays it, but Chromium's plugin-document embed is laid out 1000x150 (window width × default 150px height) — the same layout the original x86 PPAPI Flash gets in this Chromium, so it is host-page CSS, not a shim gap. Embedders that want full-window: `webContents.insertCSS('embed{height:100vh!important}')`.
Test hygiene: `tests/electron_shim.sh` now disables the macOS crash dialog (stale "Flash Player quit unexpectedly" dialogs from earlier crashes covered screenshots).

### Speed finding (tests/speed2.sh, runner)
Delivered fps is limited by Chromium's vsync/BeginFrame pacing in the headless runner VM, not by the shim: default Electron gives core≈50 / delivered≈12 fps with Graphics2D::Flush latency ≈65 ms; with `--disable-frame-rate-limit --disable-gpu-vsync` flush latency drops to ≈2 ms and delivered rises to ≈40 fps (core ≈55). Copy cost is ≈0.1 ms/frame. On a real display with a real vsync the default pacing is 60 Hz, so the shim adds no measurable overhead.

### ExternalInterface `_objectID` (native idx 1) — implemented
Dispatcher `FUN_1000acbc0` index 1 used to return undefined (`0x1000ad2f4`). Patched to a conditional cave (CAVE+128, `tools/macho_to_bundle.py`): if `ctx[7]==1` it calls host hook slot 3 (`hk_objid` → `EIK_OBJID` round-trip to the shim, which returns the embed `id`/`name` captured at DidCreate), then stores the string with `FUN_1002a5ff0` like the evalJS path; otherwise falls through to the original "undefined" return. Verified (direct mode): `ASnative(14,1)()` → page receives `flashobj`.
Broker/sandbox mode verified too: OBJID=flashobj, FROMJS result=14.

## ExternalInterface in AS3 — implemented
- AS3 natives: `_evalJS` FUN_1000aba40, `_callOut` FUN_1000ac080 (tail `br` at 0x1000ad854 patched to the callout cave), `available` FUN_1000ad868 (patched `mov x0,#1; ret`), `get objectID` FUN_1000ad580 (patched to objid cave), `_addCallback` FUN_1000ab8bc → FUN_1000ada60/ad598.
- AS3 callbacks live in the same list as AS2 (player-state+0x10, next +0x58, name +0x40); invoke via node vtable[3] = FUN_1000ac1dc(node, xml, node, 0) — the 4th arg must be 0.
- The core does not flush on a static stage, so the host also services page→AS calls from a main-thread run-loop timer.
- Verified with tests/ei3.sh: available=true, objectID, call, addCallback, and page `embed.fromJS(7)` → `FROMJS result=14`.
- AS3 verified in sandbox/broker mode too (tests/ei3_sandbox.sh: FROMJS result=14).

### Sploder EI verified (tests/sploder_ei.sh, sandbox+broker)
play.php: `window.top.location.href` eval returns the page URL. ppg.php (creator5_b22 + TextureGenBridge): `console.log` calls, `addCallback scrollEvent` -> ok, and the `setupScrolling` helper is injected via eval, all through the Chromium-sandboxed broker path.
Screenshots (sandbox+broker, job 20261217-225523-28026): play.php renders the game (Trampoline One Shot) and ppg.php shows the Physics Puzzle Maker welcome dialog, with EI active.

### SharedObject persistence — verified (tests/so3.sh)
Two separate Electron launches: run 1 → COUNT=1, run 2 → `RUN COUNT=2, flush=flushed`. Store: `~/Library/Preferences/Macromedia/Flash Player/#SharedObjects/<hash>/localhost/persisttest.sol` (the standard Flash location, same as the x86 player).

### PPB_* interfaces the browser offers (URLLoader/Flash/Clipboard/Menu)
The shim is the PPAPI *plugin*; the core is the standalone player, which does its own networking (cookies bridged), uses NSPasteboard/NSMenu natively in the host process, and has no PPB dependence. So these browser-side interfaces are not required by the core; remaining differences are limited to browser-integrated behaviours (e.g. Chromium-owned context menu, PPB_URLLoader-routed loads).

### callOut XML / audio / speed — status
* AS3 `ExternalInterface.call` in this player (35.0.0.60) goes through `_evalJS` (`__flash__toXML(fn(args))`), as seen in every probe and in Sploder; the `_callOut` XML native is not reached by normal AS code, so `EI_INVOKE` in the shim stays implemented-but-unexercised (kept for completeness).
* Audio is played by the core through CoreAudio in the host process (same hardware path Pepper Flash ultimately uses); it is not routed via PPB_Audio. Audible parity can't be verified on the headless runner.
* Delivered fps on the headless runner is bounded by Chromium's vsync (see Speed finding); a real-display measurement needs hardware not available in CI.

### x86 Pepper baseline attempt (tests/x86_baseline.sh) — partial
Rosetta installs on the runner; x86_64 Electron 11.5.0 runs under it and registers the extracted x86 Pepper Flash 32.0.0.465 ("Shockwave Flash 32.0 r0" in navigator.plugins), but the plugin content shows Chromium's plugin-placeholder icon and the scripting object never appears (`getCount` undefined) — the x86 plugin does not start in that setup (cause not diagnosed; Adobe's 32.0.0.465 contains the 2021 EOL date check, which is a likely candidate). No x86 timing was obtained, so no direct speed comparison exists. Our arm64 plugin on the same page (tests/swf/fps3.swf, stage 60 fps): Flash timeline ≈ 51–54 fps, page rAF ≈ 22–24 fps on the headless runner (Chromium vsync-limited).
Retried with the China-region x86 Pepper (34.0.0.388, no EOL date check; the dmg sha256 listed in shockpkg did not match what archive.org served, extraction still worked): same result — registered as "Shockwave Flash 34.0 r0" but never instantiates (`getCount` undefined), so the failure is not the EOL check. Cause (Rosetta/x64-Electron plugin launch on the runner) remains undiagnosed; our arm64 side measured 47.8–53.7 fps Flash timeline across runs.
Third attempt (Mach-O trimmed, codesign clean, `--enable-logging --v=1`, job 20261218-000935-1446): the x86 plugin still registers but Chromium logs no plugin-process launch or error at all and the placeholder icon stays. Baseline abandoned; the harness (tests/x86_baseline.sh) is kept for a future attempt. Our arm64 side in that run: Flash timeline 58.2 fps, page rAF 31 fps.

### Audio — verified that output is driven (tests/audio.sh)
AS3 SWF (tools/as3snd, SampleDataEvent 440 Hz sine) in the plugin: a `sample` of the host process shows a live CoreAudio IO thread (`HALC_IOThread` → `HALC_ProxyIOContext::IOWorkLoop`, ~1000/1000 samples in the IO loop) and coreaudiod logs IO contexts against the default output device. The runner only has an Apple virtual sound device, so audibility/sync cannot be judged there, but the player's audio engine runs and renders to the system output natively.
Fourth x86 diagnostic (job 20261218-004131-16716): plugin is a valid thin x86_64 Mach-O bundle (links only libSystem/libstdc++), ad-hoc signed, Electron x64 helper processes run under Rosetta, but the embed still never gets the plugin's scripting object. Unexplained; baseline remains unavailable.

### x86 baseline attempt 5 (HTTP-served page, retrying getCount)
Served over http://127.0.0.1:8123 the x86 Pepper plugin loads the SWF, but under Rosetta on the headless runner the Electron GPU process crashes ("GPU process has crashed 1 time(s)", network service restarted) before any FPS line is logged. No x86 numbers could be obtained from CI; arm64 numbers (Flash timeline ~44-58 fps, page rAF ~19-31 fps headless) stand alone. A real Mac with a display is needed for a true x86 comparison.

### x86 baseline attempt 6 (--disable-gpu --disable-gpu-compositing)
No GPU crash this time, but the x86 Pepper (CN 34.0.0.388) `getCount()` still throws "An invalid exception was thrown" on every 1 s retry for 40 s, so no x86 Flash-timeline fps was obtained. Same page on arm64: FPS flash=51.3 pageRAF=21.7. The x86 baseline remains unavailable from CI.

### x86 baseline attempts 7-10 (EI-free beacon SWF `tests/swf/fps4.swf`, no ExternalInterface needed)
`tests/x86_baseline.sh` now has the SWF report its own fps via HTTP beacons (`/fps3.swf?k=N&fps=<10x>`), so the x86 side needs no EI. arm64 numbers: ~41-58 fps ramping to ~50 (e.g. 41.7/55.3/42.4 fps, 60 fps stage, headless).
x86 Pepper under Rosetta (Electron 11.5 x64, --disable-gpu): CN 34.0.0.388 shows "not compatible with your region"; global 32.0.0.465 shows the same with a 2026 clock; with the runner clock set to 2020 (Jun / Dec 20) 32.0.0.465 and (Feb 10) 32.0.0.330 all show Adobe's "Please update to the latest version" overlay and never run the SWF (no beacons). So the x86 originals refuse to run in this setup (kill switch / update check, not a date issue); getting a baseline would need patching the x86 plugin or a real Mac with a working legacy Pepper. No x86 numbers exist.

### scrollEvent probe (tests/scrollev.sh, WHEEL=20000)
Sent 8 mouseWheel events over the ppg.php editor plus a synthetic window `scroll`/`wheel` event at 20 s. No `ei invoke` (page->AS) line appeared: wheel over the embed is consumed by the plugin (forwarded as EV_WHEEL) rather than reaching the page's setupScrolling listener, so the page never calls `scrollEvent`. Not a failure of the bridge (page->AS calls are verified with ei3/so tests); whether Pepper Flash behaves identically is unverified. SWF-side addcb for scrollEvent/renderTexture/getBridgeVersion/endCreatorTest/clearCache all OK.

### scrollEvent direct call (verified)
Page JS `document.querySelector('object').scrollEvent(-1)` on the real ppg.php editor (creator5_b22.swf, sandbox+broker): `typeof scrollEvent == function`, shim logs `CallFunction <invoke name="scrollEvent" ...>`, the call returns (undefined, the AS handler is void). So the page->AS scrollEvent path works end-to-end on the Sploder editor; the earlier wheel probe simply never made the page's own listener fire (wheel is consumed by the plugin).

### x86 Pepper "update" overlay: what is known (attempt 11, fs_usage trace)
`fs_usage -f filesys,network` while the x86 plugin shows "Please update to the latest version": the plugin process only stats its own bundle and `Pepper Data/Shockwave Flash/WritableRoot/#SharedObjects/*/macromedia.com/support/flashplayer/sys/settings.so`; no mms.cfg, no Adobe hosts, no network. So the "Adobe Flash Player is too old / update" decision is internal to the closed plugin (the same UI string block also holds the region/licensing/enterprise-error messages), and is not driven by files, network or (apparently) the clock (2026 clock -> "region" message; 2020 clocks, builds 465 and 330 -> "update"). Defeating it needs a disassembly-level patch of the x86 binary (27 MB; strings at file offset 0x11eb20d in 32.0.0.330) - not done.
- x86 run (fixed mount, 465): plugin registers as Shockwave Flash 32.0 r0, but x86 Electron GPU+network service crash under Rosetta, no beacons; retry with in-process GPU/network.

## x86 baseline outcome (final)
- Earlier x86 attempts 5-11 were invalid: a stale dmg mount made all of them load the CN build. Fixed (fresh mountpoint).
- With the real global 32.0.0.465 plugin under Rosetta (clock 2020-12-20), Electron registers "Shockwave Flash 32.0 r0" and the embed loads, then the renderer is killed ("NOT SANDBOXED ... Renderer process killed"), no macOS crash report is produced; GPU/network service crashes appear under Rosetta. No x86 fps could be obtained on the CI runner.
- Worker stalls came from a git rebase race (queue push vs result push); tools/worker.sh now recovers (sync_branch).
- arm64 (EI-free beacon SWF, 60 fps stage): ~45-59 fps steady after a slow first sample.

## LocalConnection (verified working)
- Two embeds (receiver `connect("lcx_test")`, sender `send(...)`, reply on `lcx_reply`) and a single-SWF self test all deliver messages with full ping/pong roundtrip (`tests/lc9.sh`, test SWFs `tests/swf/lc_{self,recv,send}_anim.swf`).
- The earlier `status level=error` failures were a bug in my test SWFs, not the player: the LocalConnection objects were only held in locals, so the AVM garbage-collected them and the core dropped the listener (`FUN_10010e708` skips polling when the manager's listener list is empty). Real content keeps references. No core patch needed; the sem_open mode/value wrapper in `host.m` is harmless.
- `LC_PROBE=1|2` (with FLASH_TRACE) in host.m logs the core's LocalConnection manager/listeners; `tests/lc_g7.sh` decompiles the poll/register path.

### x86 baseline retry (--no-sandbox --single-process)
x86_64 Electron 11.5.0 under Rosetta on the GitHub runner exits with SIGSEGV before loading any page, so no x86 fps/behaviour baseline is obtainable on this runner (arm64 side measured fine). A real Apple Silicon Mac with Rosetta is needed for that comparison.

### Context menu (user-observed)
User reports the right-click context menu looks the same as / very similar to the standalone player's; no difference vs the non-ARM version noticed. Treated as acceptable parity.

### AS2 ExternalInterface re-verified on the final build
`tests/ei.sh` (hand-assembled AS2 SWF, `tools/mkswf_ei.py`), direct and sandbox+broker modes: `ExternalInterface.available` true, `call("hello",42)` -> page returns 43 (`<number>43</number>`), `call("objid",...)` -> 1, `addCallback("fromJS")` registered, page `embed.fromJS(7)` -> 14. Same `_evalJS` path as AS3; `_callOut` still not reached by AS2 either.
