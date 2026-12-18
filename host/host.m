// Host executable: lives at Flash Player.app/Contents/MacOS/"Flash Player".
// Loads the converted core, hooks NSOpenGLContext flushBuffer to export frames to shared memory.
#import <Cocoa/Cocoa.h>
#import <OpenGL/gl.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <objc/message.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <stdatomic.h>
#include "../shared/frame.h"
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdlib.h>

/* LocalConnection: the core calls sem_open(name, O_CREAT) WITHOUT the mode/value varargs (garbage on the stack) and uses a SysV shm
 * segment + that semaphore as its cross-process mailbox. Route the core's imports through wrappers that supply sane args (and log). */
#include <semaphore.h>
#include <sys/shm.h>
#include <stdarg.h>
#include <errno.h>
static int lc_trace(void) { static int t = -1; if (t < 0) t = getenv("FLASH_TRACE") != NULL; return t; }
static sem_t *lc_sem_open(const char *n, int fl, ...) {
  sem_t *r = (fl & O_CREAT) ? sem_open(n, fl, (mode_t)0666, 1u) : sem_open(n, fl); int e = errno;
  if (lc_trace()) fprintf(stderr, "[host] lc sem_open(%s, 0x%x) -> %p errno=%d\n", n, fl, (void *)r, r == SEM_FAILED ? e : 0);
  errno = e; return r; }
static int lc_sem_wait(sem_t *s) { int r = sem_wait(s); int e = errno; if (lc_trace()) fprintf(stderr, "[host] lc sem_wait(%p) -> %d errno=%d\n", (void *)s, r, r ? e : 0); errno = e; return r; }
static int lc_shmget(key_t k, size_t sz, int fl) { int r = shmget(k, sz, fl); int e = errno;
  if (lc_trace()) fprintf(stderr, "[host] lc shmget(key=0x%x, %zu, 0%o) -> %d errno=%d\n", (unsigned)k, sz, fl, r, r < 0 ? e : 0); errno = e; return r; }
static void *lc_shmat(int id, const void *a, int fl) { void *r = shmat(id, a, fl); int e = errno;
  if (lc_trace()) fprintf(stderr, "[host] lc shmat(%d, 0%o) -> %p errno=%d\n", id, fl, r, r == (void *)-1 ? e : 0); errno = e; return r; }

static FrameShm *g_shm;
static void (*orig_flush)(id, SEL);

/* ---- ExternalInterface: core hooks (patched in by tools/macho_to_bundle.py) ----
   evalJS(host,js) / callOut(host,xml) run on the core's script thread; they block on the plugin (-> page JS) through shm.EiBox.
   Incoming page->AS calls are executed on that same thread (flush hook / while waiting). */
static intptr_t g_slide;
#define CORE_FN(T, a) ((T)((a) + g_slide))
static void *g_ei_player;
static void *(*core_strdup)(const char *);
static int g_ei_trace;
static char *ei_in_invoke(const char *xml);
static void ei_service_in(void) {
  EiBox *e = &g_shm->ei;
  uint32_t q = atomic_load(&e->in_seq);
  static uint32_t handled;
  if (q == handled) return;
  handled = q;
  e->in_rsp_len = 0; e->in_ok = 0;
  char *r = ei_in_invoke(e->in_req);
  if (r) { size_t n = strlen(r); if (n >= EI_BUF) n = EI_BUF - 1; memcpy(e->in_rsp, r, n); e->in_rsp[n] = 0; e->in_rsp_len = (uint32_t)n; e->in_ok = 1; }
  atomic_store(&e->in_rsp_seq, q);
}
static char *ei_xfer(uint32_t kind, const char *s) {
  EiBox *e = &g_shm->ei; size_t n = strlen(s);
  if (n >= EI_BUF) return NULL;
  memcpy(e->req, s, n + 1); e->req_len = (uint32_t)n; e->req_kind = kind; e->rsp_ok = 0;
  uint32_t q = atomic_load(&e->req_seq) + 1; atomic_store(&e->req_seq, q);
  for (int i = 0; i < 40000; i++) {   /* ~20 s */
    if (atomic_load(&e->rsp_seq) == q) { if (!e->rsp_ok) return NULL; e->rsp[EI_BUF - 1] = 0; return core_strdup(e->rsp); }
    ei_service_in();
    usleep(i < 2000 ? 100 : 500);
  }
  return NULL;
}
static void *hk_eval(void *host, const char *js) {
  if (g_ei_trace) fprintf(stderr, "[host] ei evalJS(%.200s)\n", js ? js : "(null)");
  return js ? ei_xfer(EIK_EVAL, js) : NULL;
}
static void *hk_callout(void *host, const char *xml) {
  if (g_ei_trace) fprintf(stderr, "[host] ei callOut(%.200s)\n", xml ? xml : "(null)");
  return xml ? ei_xfer(EIK_CALLOUT, xml) : NULL;
}
static void *hk_objid(void *ctx) { if (g_ei_trace) fprintf(stderr, "[host] ei objectID\n"); return ei_xfer(EIK_OBJID, ""); }
static void hk_addcb(void *host, const char *name, void *player, void *node) {
  g_ei_player = player;
  if (g_ei_trace) fprintf(stderr, "[host] ei addCallback(%s) player=%p node=%p vt=%p\n", name, player, node, node ? *(void **)node : NULL);
  if (name) ei_xfer(EIK_ADDCB, name);
}
/* page -> AS: find the registered callback node by name (AS2 callback list at player-state+0x10, next at +0x58, name at +0x40) and invoke it */
static char *ei_in_invoke(const char *xml) {
  if (!g_ei_player) return NULL;
  const char *p = strstr(xml, "name=\""); if (!p) return NULL; p += 6;
  const char *q = strchr(p, '"'); if (!q) return NULL;
  char name[256]; size_t n = (size_t)(q - p); if (n >= sizeof name) return NULL; memcpy(name, p, n); name[n] = 0;
  char *S = CORE_FN(char *(*)(void *), 0x10037b82c)(g_ei_player);
  for (char *node = *(char **)(S + 0x10); node; node = *(char **)(node + 0x58)) {
    const char *nm = *(const char **)(node + 0x40);
    if (nm && !strcmp(nm, name)) {
      void **vt = *(void ***)node;
      if (g_ei_trace) fprintf(stderr, "[host] ei invoke %s node=%p vt[3]=%p\n", name, node, vt[3]);
      return ((char *(*)(void *, const char *, void *, unsigned long))vt[3])(node, xml, node, 0);
    }
  }
  if (g_ei_trace) fprintf(stderr, "[host] ei invoke: no callback '%s'\n", name);
  return NULL;
}
static void ei_install(const char *core_path) {
  g_ei_trace = getenv("FLASH_TRACE") != NULL; int found = 0;
  for (uint32_t i = 0; i < _dyld_image_count(); i++) {
    const char *nm = _dyld_get_image_name(i);
    if (nm && !strcmp(nm, core_path)) { g_slide = _dyld_get_image_vmaddr_slide(i); found = 1; break; }
  }
  if (!found) {  /* core_path may be non-canonical (".." components): match by realpath / suffix */
    char rp[PATH_MAX]; const char *want = realpath(core_path, rp) ? rp : core_path;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
      const char *nm = _dyld_get_image_name(i); char r2[PATH_MAX];
      if (nm && (!strcmp(nm, want) || (realpath(nm, r2) && !strcmp(r2, want)))) { g_slide = _dyld_get_image_vmaddr_slide(i); found = 1; break; }
    }
  }
  if (!found) { fprintf(stderr, "[host] ei: core image not found, ExternalInterface disabled\n"); return; }
  core_strdup = CORE_FN(void *(*)(const char *), 0x1000c9808);
  void **slots = (void **)(0x100b76000 + g_slide);
  slots[0] = (void *)hk_eval; slots[1] = (void *)hk_callout; slots[2] = (void *)hk_addcb; slots[3] = (void *)hk_objid;
  { void **g = (void **)(0x100b25000 + g_slide);   /* core's lazy-pointer slots */
    g[(0x4d8) / 8] = (void *)lc_sem_open; g[(0x4e8) / 8] = (void *)lc_sem_wait; g[(0x528) / 8] = (void *)lc_shmget; g[(0x510) / 8] = (void *)lc_shmat; }
  if (g_ei_trace) fprintf(stderr, "[host] ei hooks installed slide=%#lx\n", (long)g_slide);
  /* static stages never flush: also service page->AS calls from a main-thread run-loop timer */
  CFRunLoopTimerRef t = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 0.05, 0.01, 0, 0, ^(CFRunLoopTimerRef tm) { if (g_shm) ei_service_in(); });
  CFRunLoopAddTimer(CFRunLoopGetMain(), t, kCFRunLoopCommonModes);
  if (getenv("LC_PROBE")) {   /* diagnostics: log the player's LocalConnection manager; LC_PROBE=2 also drives the core's poll */
    int mode = atoi(getenv("LC_PROBE"));
    CFRunLoopTimerRef t2 = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 1.0, 0.5, 0, 0, ^(CFRunLoopTimerRef tm) {
      if (!g_ei_player) return;
      void **p = (void **)g_ei_player;
      fprintf(stderr, "[host] lcprobe player=%p [0x156]=%p [0x158]=%p\n", g_ei_player, p[0x156], p[0x158]);
      if (p[0x156]) { char *m = (char *)p[0x156]; char *b = m + *(long *)(*(char **)m - 0x80); void **vt = *(void ***)b;
        fprintf(stderr, "[host] lcprobe mgr=%p vt0=%p base=%p vtb:", m, *(void **)m, b);
        for (int i = 0; i < 16; i++) fprintf(stderr, " %lx", (long)vt[i] - (long)g_slide); fprintf(stderr, "\n"); }
      if (p[0x156]) { long *m = (long *)p[0x156];
        for (long *n = (long *)m[2]; n; n = (long *)n[2]) { const char *nm = ((const char *(*)(void *))(*(void ***)n)[3])(n);
          fprintf(stderr, "[host] lcprobe listener %p name='%s' [1]=%lx\n", n, nm ? nm : "(null)", n[1]); }
        fprintf(stderr, "[host] lcprobe mgr fields: 2=%lx 3=%lx 8=%lx(+0x40) 9=%lx 10=%lx(+0x50) 11=%lx(+0x58) 12=%lx\n", m[2], m[3], m[8], m[9], m[10], m[11], m[12]); }
      if (mode >= 2 && p[0x156]) CORE_FN(void (*)(void *), 0x10010e708)(p[0x156]);
    });
    CFRunLoopAddTimer(CFRunLoopGetMain(), t2, kCFRunLoopCommonModes);
  }
}

static void hooked_flush(id self, SEL _cmd) {
  if (g_shm) {
    ei_service_in();
    GLint vp[4]; glGetIntegerv(GL_VIEWPORT, vp);
    uint32_t w = vp[2], h = vp[3];
    if (w && h && w <= FRAME_MAXW && h <= FRAME_MAXH) {
      glPixelStorei(GL_PACK_ALIGNMENT, 4);
      glReadBuffer(GL_BACK);
      uint8_t *dst = g_shm->pixels[(atomic_load(&g_shm->seq) + 1) & 1];
      glReadPixels(0, 0, w, h, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, dst);
      g_shm->w = w; g_shm->h = h; g_shm->stride = w * 4;
      atomic_fetch_add(&g_shm->seq, 1);
    }
  }
  orig_flush(self, _cmd);
}

static NSView *find_fpview(NSView *v) {
  if ([NSStringFromClass([v class]) containsString:@"FPContentView"]) return v;
  for (NSView *c in v.subviews) { NSView *r = find_fpview(c); if (r) return r; }
  return nil;
}
static NSView *g_fpview;
static NSWindow *flash_window(void) {
  if (g_fpview && g_fpview.window) return g_fpview.window;
  for (NSWindow *w in NSApp.windows) { NSView *v = find_fpview(w.contentView); if (v) { g_fpview = v; return w; } }
  return nil;
}
static const struct { int vk, mac; } kmap[] = {
  {8,51},{9,48},{13,36},{27,53},{32,49},{37,123},{38,126},{39,124},{40,125},{16,56},{17,59},{18,58},{46,117},{36,115},{35,119},{33,116},{34,121},
  {65,0},{83,1},{68,2},{70,3},{72,4},{71,5},{90,6},{88,7},{67,8},{86,9},{66,11},{81,12},{87,13},{69,14},{82,15},{89,16},{84,17},
  {49,18},{50,19},{51,20},{52,21},{54,22},{53,23},{187,24},{57,25},{55,26},{189,27},{56,28},{48,29},{221,30},{79,31},{85,32},{219,33},{73,34},{80,35},
  {76,37},{74,38},{222,39},{75,40},{186,41},{220,42},{188,43},{191,44},{78,45},{77,46},{190,47},{192,50},
  {112,122},{113,120},{114,99},{115,118},{116,96},{117,97},{118,98},{119,100},{120,101},{121,109},{122,103},{123,111}};
static int mac_key(int vk) { for (size_t i = 0; i < sizeof kmap / sizeof *kmap; i++) if (kmap[i].vk == vk) return kmap[i].mac; return -1; }
static NSString *key_chars(int vk) {
  unichar c = 0;
  switch (vk) { case 37: c = 0xF702; break; case 38: c = 0xF700; break; case 39: c = 0xF703; break; case 40: c = 0xF701; break;
    case 13: c = 13; break; case 27: c = 27; break; case 9: c = 9; break; case 8: c = 127; break; case 32: c = ' '; break;
    default: if (vk >= 65 && vk <= 90) c = vk + 32; else if (vk >= 48 && vk <= 57) c = vk; else if (vk >= 112 && vk <= 123) c = 0xF704 + (vk - 112); }
  return c ? [NSString stringWithCharacters:&c length:1] : @"";
}
static NSEventModifierFlags mods(int m) { return ((m & 1) ? NSEventModifierFlagShift : 0) | ((m & 2) ? NSEventModifierFlagControl : 0) | ((m & 4) ? NSEventModifierFlagOption : 0) | ((m & 8) ? NSEventModifierFlagCommand : 0); }
static int g_down; static NSPoint g_last;
static void pump_resize(void) {
  if (!g_shm || !g_shm->want_w || !g_shm->want_h) return;
  NSWindow *w = flash_window(); if (!w || !g_fpview) return;
  NSSize cs = g_fpview.bounds.size; if ((int)cs.width == (int)g_shm->want_w && (int)cs.height == (int)g_shm->want_h) return;
  fprintf(stderr, "[host] resize %dx%d -> %ux%u\n", (int)cs.width, (int)cs.height, g_shm->want_w, g_shm->want_h);
  [w setContentSize:NSMakeSize(g_shm->want_w, g_shm->want_h)];
}
static void pump_input(void) {
  pump_resize();
  if (!g_shm) return;
  uint32_t t = atomic_load(&g_shm->in_tail), h = atomic_load(&g_shm->in_head);
  if (t == h) return;
  NSWindow *w = flash_window(); fprintf(stderr, "[host] input %u events, window=%p\n", h - t, w); if (!w) { atomic_store(&g_shm->in_tail, h); return; }
  static int once; 
  if (!once) { once = 1;
    [NSApp activateIgnoringOtherApps:YES];
    for (NSWindow *x in NSApp.windows) fprintf(stderr, "[host] window %s title=%s %s\n", object_getClassName(x), x.title.UTF8String, NSStringFromRect(x.frame).UTF8String);
    NSView *fv = g_fpview; if (fv) [w makeFirstResponder:fv];
    fprintf(stderr, "[host] fv=%p active=%d key=%d fr=%s\n", fv, NSApp.isActive, w.isKeyWindow, object_getClassName(w.firstResponder)); }
  { static int keyed; if (!keyed) { keyed = 1; /* headless: no real activation happens, tell the core its window is key/focused */
      NSNotification *kn = [NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:w];
      if ([w respondsToSelector:@selector(windowDidBecomeKey:)]) [(id)w windowDidBecomeKey:kn];
      [[NSNotificationCenter defaultCenter] postNotification:kn];
      [[NSNotificationCenter defaultCenter] postNotificationName:NSApplicationDidBecomeActiveNotification object:NSApp]; } }
  [w setAcceptsMouseMovedEvents:YES]; if (!w.isKeyWindow) [w makeKeyAndOrderFront:nil];
  NSSize sz = g_fpview.bounds.size; double vw = g_shm->view_w ?: sz.width, vh = g_shm->view_h ?: sz.height;
  for (; t != h; t++) {
    InEv e = g_shm->ring[t % RING_N];
    NSTimeInterval ts = [NSProcessInfo processInfo].systemUptime;
    if (e.type == EV_MDOWN || e.type == EV_MUP || e.type == EV_MMOVE || e.type == EV_MLEAVE) {
      if (e.type != EV_MLEAVE) g_last = NSMakePoint(e.a * sz.width / vw, sz.height - e.b * sz.height / vh);
      NSEventType et = e.type == EV_MDOWN ? NSEventTypeLeftMouseDown : e.type == EV_MUP ? NSEventTypeLeftMouseUp : (g_down ? NSEventTypeLeftMouseDragged : NSEventTypeMouseMoved);
      if (e.c == 2 && e.type != EV_MMOVE) et = e.type == EV_MDOWN ? NSEventTypeRightMouseDown : NSEventTypeRightMouseUp;
      if (e.type == EV_MDOWN) g_down = 1; if (e.type == EV_MUP) g_down = 0;
      NSEvent *ev = [NSEvent mouseEventWithType:et location:g_last modifierFlags:mods(e.d) timestamp:ts windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:e.type == EV_MDOWN ? 1 : 0];
      /* NSWindow's own dispatch swallows synthetic clicks in a headless app; call the core window's handlers directly */
      switch (et) { case NSEventTypeLeftMouseDown: [w mouseDown:ev]; break; case NSEventTypeLeftMouseUp: [w mouseUp:ev]; break; case NSEventTypeLeftMouseDragged: [w mouseDragged:ev]; break;
        case NSEventTypeRightMouseDown: [w rightMouseDown:ev]; break; case NSEventTypeRightMouseUp: [w rightMouseUp:ev]; break; default: [w sendEvent:ev]; }
    } else if (e.type == EV_WHEEL) {
      CGEventRef c = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 2, (int)(e.b / 100), (int)(e.a / 100));
      NSEvent *ev = [NSEvent eventWithCGEvent:c]; CFRelease(c); [w sendEvent:ev];
    } else if (e.type == EV_KDOWN || e.type == EV_KUP) {
      int mk = mac_key(e.a); if (mk < 0) continue; NSString *ch = key_chars(e.a);
      NSEvent *ev = [NSEvent keyEventWithType:e.type == EV_KDOWN ? NSEventTypeKeyDown : NSEventTypeKeyUp location:NSZeroPoint modifierFlags:mods(e.d) timestamp:ts windowNumber:w.windowNumber context:nil characters:ch charactersIgnoringModifiers:ch isARepeat:NO keyCode:mk];
      fprintf(stderr, "[host] key %s code=%d mk=%d\n", e.type == EV_KDOWN ? "down" : "up", e.a, mk);
      if (g_fpview) { if (e.type == EV_KDOWN) { /* interpretKeyEvents (text input system) does nothing headless: feed the core's key entry point directly */ unsigned ch0 = ch.length ? [ch characterAtIndex:0] : 0; ((void(*)(id, SEL, unsigned, unsigned, unsigned))objc_msgSend)(g_fpview, sel_registerName("sendFlashKey:keyCode:modifiers:"), ch0, mk, 0); } else [g_fpview keyUp:ev]; } else [w sendEvent:ev];
    }
  }
  atomic_store(&g_shm->in_tail, h);
}

// ---- cookie sync with Electron (see electron/flash-cookies.js): the core uses the process-wide NSHTTPCookieStorage ----
static NSString *ck_dir; static NSMutableDictionary<NSString *, NSString *> *ck_known; static double ck_in_mtime; static NSString *ck_last_out = @"";
static NSString *ck_key(NSString *n, NSString *d, NSString *p) { return [NSString stringWithFormat:@"%@|%@|%@", d, p, n]; }
static void ck_import(void) {
  NSString *f = [ck_dir stringByAppendingPathComponent:@"to_flash.json"];
  NSDictionary *at = [[NSFileManager defaultManager] attributesOfItemAtPath:f error:nil]; if (!at) return;
  double mt = [at.fileModificationDate timeIntervalSince1970]; if (mt == ck_in_mtime) return; ck_in_mtime = mt;
  NSData *d = [NSData dataWithContentsOfFile:f]; NSArray *arr = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil; if (![arr isKindOfClass:[NSArray class]]) return;
  NSHTTPCookieStorage *st = [NSHTTPCookieStorage sharedHTTPCookieStorage];
  for (NSDictionary *c in arr) {
    NSMutableDictionary *pr = [NSMutableDictionary dictionary];
    pr[NSHTTPCookieName] = c[@"name"]; pr[NSHTTPCookieValue] = c[@"value"]; pr[NSHTTPCookiePath] = c[@"path"] ?: @"/";
    NSString *dom = c[@"domain"]; if ([c[@"hostOnly"] boolValue] && [dom hasPrefix:@"."]) dom = [dom substringFromIndex:1]; pr[NSHTTPCookieDomain] = dom;
    if ([c[@"secure"] boolValue]) pr[NSHTTPCookieSecure] = @"TRUE";
    if ([c[@"httpOnly"] boolValue]) pr[@"HttpOnly"] = @"TRUE";
    double ex = [c[@"expires"] doubleValue]; if (ex > 0) pr[NSHTTPCookieExpires] = [NSDate dateWithTimeIntervalSince1970:ex];
    NSHTTPCookie *k = [NSHTTPCookie cookieWithProperties:pr]; if (!k) continue;
    [st setCookie:k]; ck_known[ck_key(k.name, k.domain, k.path)] = k.value;
  }
}
static void ck_export(void) {  // cookies the core received/changed (not just echoes of what we imported)
  NSMutableArray *out = [NSMutableArray array];
  for (NSHTTPCookie *k in [NSHTTPCookieStorage sharedHTTPCookieStorage].cookies) {
    NSString *key = ck_key(k.name, k.domain, k.path); if ([ck_known[key] isEqualToString:k.value]) continue;
    [out addObject:@{@"name": k.name, @"value": k.value, @"domain": k.domain, @"path": k.path ?: @"/", @"secure": @(k.isSecure), @"httpOnly": @(k.isHTTPOnly), @"hostOnly": @(![k.domain hasPrefix:@"."]), @"expires": @(k.expiresDate ? [k.expiresDate timeIntervalSince1970] : 0)}];
  }
  NSData *d = [NSJSONSerialization dataWithJSONObject:out options:0 error:nil]; NSString *js = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
  if ([js isEqualToString:ck_last_out] || !out.count) return; ck_last_out = js;
  NSString *f = [ck_dir stringByAppendingPathComponent:@"from_flash.json"]; [d writeToFile:f atomically:YES];
  for (NSDictionary *c in out) ck_known[ck_key(c[@"name"], c[@"domain"], c[@"path"])] = c[@"value"];
  fprintf(stderr, "[host] cookies exported: %lu\n", (unsigned long)out.count);
}
static void ck_start(void) {
  const char *d = getenv("FLASH_COOKIE_DIR"); if (!d) return; ck_dir = @(d); ck_known = [NSMutableDictionary dictionary];
  ck_import();
  [[NSNotificationCenter defaultCenter] addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
    [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) { ck_import(); ck_export(); }]; }];
}
static void hide_windows(NSNotification *n) {
  NSWindow *w = n.object; [w setAlphaValue:0];
  [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}
int main(int argc, char **argv) {
  // argv: host <core.bundle> <shm path> <swf>
  // env: FLASH_CORE (bundle path), FLASH_SHM (shm path); argv[1] = SWF path/URL only (the core treats every argv as a document)
  const char *core_path = getenv("FLASH_CORE"), *shm_path = getenv("FLASH_SHM");
  if (!core_path || !shm_path || argc < 2) { fprintf(stderr, "usage: FLASH_CORE=.. FLASH_SHM=.. host <swf|url>\n"); return 2; }
  int fd = open(shm_path, O_RDWR | O_CREAT, 0600);
  ftruncate(fd, sizeof(FrameShm));
  g_shm = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  g_shm->magic = FRAME_MAGIC;
  Method m = class_getInstanceMethod([NSOpenGLContext class], @selector(flushBuffer));
  orig_flush = (void *)method_getImplementation(m);
  method_setImplementation(m, (IMP)hooked_flush);
  [[NSNotificationCenter defaultCenter] addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n){
    [NSTimer scheduledTimerWithTimeInterval:0.004 repeats:YES block:^(NSTimer *t){ pump_input(); }];
    [[NSRunLoop currentRunLoop] addTimer:[NSTimer timerWithTimeInterval:0.004 repeats:YES block:^(NSTimer *t){ pump_input(); }] forMode:NSEventTrackingRunLoopMode]; }];
  if (!getenv("FLASH_SHOW"))
    [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidUpdateNotification object:nil queue:nil usingBlock:^(NSNotification *n){ hide_windows(n); }];
  /* headless CI/hidden window: the app can never really become active/key, so report it as such (core drops clicks/keys otherwise) */
  { Method a = class_getInstanceMethod([NSWindow class], @selector(isKeyWindow)); method_setImplementation(a, imp_implementationWithBlock(^BOOL(id s_) { return YES; }));
    Method b = class_getInstanceMethod([NSApplication class], @selector(isActive)); method_setImplementation(b, imp_implementationWithBlock(^BOOL(id s_) { return YES; })); }
  if (getenv("FLASH_TRACE")) {  /* log URL launches (getURL / javascript: etc.) */
    Class W = [NSWorkspace class];
    Method o1 = class_getInstanceMethod(W, @selector(openURL:)); BOOL (*oi1)(id, SEL, NSURL *) = (void *)method_getImplementation(o1);
    method_setImplementation(o1, imp_implementationWithBlock(^BOOL(id s_, NSURL *u) { fprintf(stderr, "[host] openURL: %s\n", u.absoluteString.UTF8String); return oi1(s_, @selector(openURL:), u); }));
    SEL sl = @selector(openURL:configuration:completionHandler:); Method o2 = class_getInstanceMethod(W, sl);
    if (o2) { void (*oi2)(id, SEL, NSURL *, id, id) = (void *)method_getImplementation(o2);
      method_setImplementation(o2, imp_implementationWithBlock(^(id s_, NSURL *u, id c, id h) { fprintf(stderr, "[host] openURL:config: %s\n", u.absoluteString.UTF8String); oi2(s_, sl, u, c, h); })); }
  }
  ck_start();
  void *h = dlopen(core_path, RTLD_NOW);
  if (!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 3; }
  ei_install(core_path);
  int (*cm)(int, char **) = dlsym(h, "main");
  char *a[] = {"Flash Player", argv[1], NULL};
  return cm(2, a);
}
