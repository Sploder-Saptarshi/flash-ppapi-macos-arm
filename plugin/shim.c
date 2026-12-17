// Native arm64 PPAPI "Flash" plugin shim. Spawns the hosted arm64 Flash core (host/host.m)
// as a child and blits its exported frames to PPB_Graphics2D.
#include <dlfcn.h>
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <errno.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <dirent.h>
#include <mach/mach.h>
#include <servers/bootstrap.h>
#include <time.h>
#include "ppapi/c/pp_errors.h"
#include "ppapi/c/ppb.h"
#include "ppapi/c/ppb_core.h"
#include "ppapi/c/ppb_graphics_2d.h"
#include "ppapi/c/ppb_image_data.h"
#include "ppapi/c/ppb_instance.h"
#include "ppapi/c/ppb_url_loader.h"
#include "ppapi/c/ppb_url_response_info.h"
#include "ppapi/c/pp_var.h"
#include "ppapi/c/ppb_view.h"
#include "ppapi/c/ppb_input_event.h"
#include "ppapi/c/ppp_input_event.h"
#include "ppapi/c/ppb_var.h"
#include "ppapi/c/dev/ppb_url_util_dev.h"
#include "ppapi/c/ppp.h"
#include "ppapi/c/ppp_instance.h"
#include "../shared/frame.h"

extern char **environ;
static PPB_GetInterface g_get;
static const struct PPB_Core_1_0 *core;
static const struct PPB_Graphics2D_1_1 *g2d;
static const struct PPB_ImageData_1_0 *img;
static const struct PPB_Instance_1_0 *inst_if;
static const struct PPB_View_1_2 *view_if;
static FILE *logf_;
#define LOG(...) do { if (!logf_) logf_ = fopen(getenv("SHIM_LOG") ? getenv("SHIM_LOG") : "/tmp/shim.log", "a"); if (logf_) { fprintf(logf_, __VA_ARGS__); fputc('\n', logf_); fflush(logf_); } if (getenv("SHIM_STDERR")) { fprintf(stderr, "[shim] "); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } while (0)

typedef struct Inst {
  PP_Instance inst; PP_Resource g; struct PP_Size size; pid_t child; FrameShm *shm;
  uint32_t last_seq; int flushing; char shmpath[PATH_MAX]; int active;
  double t0; uint32_t seq0, delivered;
  PP_Resource reuse; struct PP_Size reuse_sz; double ft0, a_create, a_copy, a_flush; uint32_t n_stat;
} Inst;
static int mode_ = -1;  // SHIM_MODE: 0 ReplaceContents(new image), 1 PaintImageData(reused image)
#define MAXI 16
static Inst *insts[MAXI];
static Inst *find(PP_Instance i) { for (int k = 0; k < MAXI; k++) if (insts[k] && insts[k]->inst == i) return insts[k]; return NULL; }
static const struct PPB_Var_1_2 *var_if;
static const struct PPB_InputEvent_1_0 *in_if;
static const struct PPB_MouseInputEvent_1_1 *mouse_if;
static const struct PPB_KeyboardInputEvent_1_2 *key_if;
static const struct PPB_WheelInputEvent_1_0 *wheel_if;
static const struct PPB_URLUtil_Dev_0_7 *url_if;

static void tick(void *u, int32_t r);
static void schedule(Inst *I, int ms) { core->CallOnMainThread(ms, PP_MakeCompletionCallback(tick, I), 0); }
static double now_s(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static void pump(Inst *S);
static void flushed(void *u, int32_t r) { Inst *S = u; S->a_flush += now_s() - S->ft0; S->n_stat++; S->flushing = 0; if (S->active) pump(S); /* deliver pending frame immediately */ }

static void pump(Inst *S) {
  if (S->shm && S->g && !S->flushing) {
    uint32_t seq = atomic_load(&S->shm->seq);
    if (seq != S->last_seq && S->shm->w && S->shm->h) {
      S->last_seq = seq;
      uint32_t w = S->shm->w, h = S->shm->h, stride = S->shm->stride;
      const uint8_t *src = S->shm->pixels[seq & 1];
      struct PP_Size sz = S->size;
      if (mode_ < 0) { const char *m = getenv("SHIM_MODE"); mode_ = m ? atoi(m) : 1; }
      double ta = now_s();
      PP_Resource im;
      if (mode_ == 1 && S->reuse && S->reuse_sz.width == sz.width && S->reuse_sz.height == sz.height) im = S->reuse;
      else {
        if (S->reuse) { core->ReleaseResource(S->reuse); S->reuse = 0; }
        im = img->Create(S->inst, img->GetNativeImageDataFormat(), &sz, PP_FALSE);
        if (mode_ == 1) { S->reuse = im; S->reuse_sz = sz; }
      }
      double tb = now_s();
      struct PP_ImageDataDesc d;
      if (im && img->Describe(im, &d)) {
        uint8_t *dst = img->Map(im);
        uint32_t cw = w < (uint32_t)sz.width ? w : (uint32_t)sz.width, ch = h < (uint32_t)sz.height ? h : (uint32_t)sz.height;
        for (uint32_t y = 0; y < ch; y++)  // GL is bottom-up
          memcpy(dst + (size_t)y * d.stride, src + (size_t)(h - 1 - y) * stride, (size_t)cw * 4);
        double tc = now_s(); S->a_create += tb - ta; S->a_copy += tc - tb;
        if (mode_ == 1) { struct PP_Point pt = {0, 0}; g2d->PaintImageData(S->g, im, &pt, NULL); }
        else g2d->ReplaceContents(S->g, im);
        S->flushing = 1; S->delivered++; S->ft0 = now_s();
        if (g2d->Flush(S->g, PP_MakeCompletionCallback(flushed, S)) != PP_OK_COMPLETIONPENDING) S->flushing = 0;
      }
      if (mode_ != 1) core->ReleaseResource(im);
    }
  }
}

static void tick(void *u, int32_t r) {
  Inst *S = u;
  if (!S->active) { free(S); return; }
  if (S->shm) { double t=now_s(); if (!S->t0) { S->t0=t; S->seq0=atomic_load(&S->shm->seq);} else if (t-S->t0>=2) { uint32_t q=atomic_load(&S->shm->seq); double n = S->n_stat ? S->n_stat : 1; LOG("FPS inst=%d mode=%d core=%.1f delivered=%.1f create=%.2fms copy=%.2fms flushlat=%.1fms", (int)S->inst, mode_, (q-S->seq0)/(t-S->t0), S->delivered/(t-S->t0), S->a_create*1e3/n, S->a_copy*1e3/n, S->a_flush*1e3/n); S->a_create = S->a_copy = S->a_flush = 0; S->n_stat = 0; S->t0=t; S->seq0=q; S->delivered=0; } }
  if (!S->shm) {
    int fd = open(S->shmpath, O_RDWR);
    if (fd >= 0) { S->shm = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0); close(fd); if (S->shm == MAP_FAILED) S->shm = NULL; else { S->shm->want_w = S->size.width; S->shm->want_h = S->size.height; } }
  }
  pump(S);
  schedule(S, 4);
}

static void append_q(char *url, size_t n, const char *fv) {
  if (!fv || !*fv) return;
  strncat(url, strchr(url, '?') ? "&" : "?", n - strlen(url) - 1);
  strncat(url, fv, n - strlen(url) - 1);
}
static void bundle_path(char *out) {
  Dl_info di; dladdr((void *)&bundle_path, &di);
  char p[PATH_MAX]; strncpy(p, di.dli_fname, sizeof p - 1); p[sizeof p - 1] = 0;
  snprintf(out, PATH_MAX, "%s/../Resources/host/Flash Player.app/Contents/MacOS", dirname(p));
}

static void start_instance(PP_Instance i, const char *url) {
  if (find(i)) return;
  Inst *S = calloc(1, sizeof *S); S->inst = i; S->active = 1;
  for (int k = 0; k < MAXI; k++) if (!insts[k]) { insts[k] = S; break; }
  snprintf(S->shmpath, sizeof S->shmpath, "/tmp/flashshim-%d-%d", getpid(), (int)i);
  unlink(S->shmpath);
  char mac[PATH_MAX]; bundle_path(mac);
  char exe[PATH_MAX], coreb[PATH_MAX];
  snprintf(exe, sizeof exe, "%s/Flash Player", mac);
  snprintf(coreb, sizeof coreb, "%s/core.bundle", mac);
  char *args[] = {exe, url, NULL};
  size_t ne = 0; while (environ[ne]) ne++;
  char **env = calloc(ne + 3, sizeof *env); memcpy(env, environ, ne * sizeof *env);
  char e1[PATH_MAX + 16], e2[PATH_MAX + 16]; snprintf(e1, sizeof e1, "FLASH_CORE=%s", coreb); snprintf(e2, sizeof e2, "FLASH_SHM=%s", S->shmpath);
  env[ne] = e1; env[ne + 1] = e2;
  int rc = posix_spawn(&S->child, exe, NULL, NULL, args, env); free(env);
  LOG("spawn rc=%d pid=%d", rc, (int)S->child);
  in_if->RequestInputEvents(i, PP_INPUTEVENT_CLASS_MOUSE | PP_INPUTEVENT_CLASS_WHEEL | PP_INPUTEVENT_CLASS_KEYBOARD);
  schedule(S, 4);
}

static PP_Bool DidCreate(PP_Instance i, uint32_t argc, const char *argn[], const char *argv[]) {
  const char *src = NULL, *fv = NULL;
  for (uint32_t k = 0; k < argc; k++) {
    if (!strcasecmp(argn[k], "src")) src = argv[k];
    if (!strcasecmp(argn[k], "flashvars")) fv = argv[k];
  }
  LOG("DidCreate inst=%d src=%s flashvars=%s", (int)i, src ? src : "(null)", fv ? fv : "(null)");
  if (!src || !*src) return PP_TRUE;  // nothing to play (probe instance)
  char url[8192]; snprintf(url, sizeof url, "%s", src);
  if (url_if && var_if) {  // absolute URL of the plugin source
    struct PP_Var v = url_if->GetPluginInstanceURL(i, NULL);
    if (v.type == PP_VARTYPE_STRING) { uint32_t n; const char *c = var_if->VarToUtf8(v, &n); if (c && n && n < sizeof url) { memcpy(url, c, n); url[n] = 0; } var_if->Release(v); }
    else LOG("GetPluginInstanceURL gave type %d", (int)v.type);
  }
  if (!strncmp(url, "file://", 7)) memmove(url, url + 7, strlen(url) - 6);
  else append_q(url, sizeof url, fv);
  LOG("resolved url=%s", url);
  start_instance(i, url);
  return PP_TRUE;
}
static void DidDestroy(PP_Instance i) {
  Inst *S = find(i); if (!S) return;
  for (int k = 0; k < MAXI; k++) if (insts[k] == S) insts[k] = NULL;
  S->active = 0; if (S->child > 0) kill(S->child, SIGTERM);
  if (S->shm) munmap(S->shm, sizeof(FrameShm));
  unlink(S->shmpath);  // S freed by its next tick
}
static void DidChangeView(PP_Instance i, PP_Resource view) {
  Inst *S = find(i); if (!S) return;
  struct PP_Rect r; if (!view_if->GetRect(view, &r)) return;
  LOG("view inst=%d %dx%d", (int)i, r.size.width, r.size.height);
  if (S->shm) { S->shm->want_w = r.size.width; S->shm->want_h = r.size.height; }
  if (S->g && r.size.width == S->size.width && r.size.height == S->size.height) return;
  if (S->g) core->ReleaseResource(S->g);
  S->size = r.size;
  if (S->shm) { S->shm->want_w = r.size.width; S->shm->want_h = r.size.height; }
  S->g = g2d->Create(i, &S->size, PP_TRUE);
  inst_if->BindGraphics(i, S->g);
}
static void push_ev(Inst *S, int type, int a, int b, int c, int d) {
  if (!S->shm) return;
  uint32_t h = atomic_load(&S->shm->in_head);
  if (h - atomic_load(&S->shm->in_tail) >= RING_N) return;
  S->shm->ring[h % RING_N] = (InEv){type, a, b, c, d};
  atomic_store(&S->shm->in_head, h + 1);
}
static PP_Bool HandleInputEvent(PP_Instance i, PP_Resource ev) {
  Inst *S = find(i); LOG("input inst=%d type=%d S=%p shm=%p", (int)i, (int)in_if->GetType(ev), (void*)S, S ? (void*)S->shm : NULL); if (!S || !S->shm) return PP_FALSE;
  S->shm->view_w = S->size.width; S->shm->view_h = S->size.height;
  uint32_t m = in_if->GetModifiers(ev);
  switch (in_if->GetType(ev)) {
    case PP_INPUTEVENT_TYPE_MOUSEDOWN: case PP_INPUTEVENT_TYPE_MOUSEUP: case PP_INPUTEVENT_TYPE_MOUSEMOVE: case PP_INPUTEVENT_TYPE_MOUSEENTER: {
      struct PP_Point p = mouse_if->GetPosition(ev); int t = in_if->GetType(ev);
      push_ev(S, t == PP_INPUTEVENT_TYPE_MOUSEDOWN ? EV_MDOWN : t == PP_INPUTEVENT_TYPE_MOUSEUP ? EV_MUP : EV_MMOVE, p.x, p.y, mouse_if->GetButton(ev), m);
      return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_MOUSELEAVE: push_ev(S, EV_MLEAVE, 0, 0, 0, m); return PP_TRUE;
    case PP_INPUTEVENT_TYPE_WHEEL: { struct PP_FloatPoint d = wheel_if->GetDelta(ev); push_ev(S, EV_WHEEL, (int)(d.x * 100), (int)(d.y * 100), 0, m); return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_RAWKEYDOWN: case PP_INPUTEVENT_TYPE_KEYDOWN: {
      /* real keyboards send RAWKEYDOWN then CHAR; synthetic events send KEYDOWN only: accept either, once per press */
      static uint32_t raw_code; uint32_t kc = key_if->GetKeyCode(ev);
      if (in_if->GetType(ev) == PP_INPUTEVENT_TYPE_RAWKEYDOWN) raw_code = kc;
      else if (raw_code == kc) return PP_TRUE;
      push_ev(S, EV_KDOWN, kc, 0, 0, m); return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_KEYUP: push_ev(S, EV_KUP, key_if->GetKeyCode(ev), 0, 0, m); return PP_TRUE;
    case PP_INPUTEVENT_TYPE_CHAR: return PP_TRUE;
    default: return PP_FALSE;
  }
}
static struct PPP_InputEvent_0_1 ppp_input = {HandleInputEvent};
static void DidChangeFocus(PP_Instance i, PP_Bool f) {}
/* a .swf opened as the top-level document: take the URL from the response, the core fetches the SWF itself */
static PP_Bool HandleDocumentLoad(PP_Instance i, PP_Resource l) {
  if (find(i)) return PP_TRUE;
  const struct PPB_URLLoader_1_0 *ul = g_get(PPB_URLLOADER_INTERFACE_1_0); const struct PPB_URLResponseInfo_1_0 *ri = g_get(PPB_URLRESPONSEINFO_INTERFACE_1_0);
  if (!ul || !ri || !var_if) return PP_FALSE;
  PP_Resource resp = ul->GetResponseInfo(l); if (!resp) return PP_FALSE;
  struct PP_Var v = ri->GetProperty(resp, PP_URLRESPONSEPROPERTY_URL);
  char url[8192] = ""; if (v.type == PP_VARTYPE_STRING) { uint32_t n; const char *c = var_if->VarToUtf8(v, &n); if (c && n < sizeof url) { memcpy(url, c, n); url[n] = 0; } var_if->Release(v); }
  core->ReleaseResource(resp);
  LOG("HandleDocumentLoad inst=%d url=%s", (int)i, url);
  if (!*url) return PP_FALSE;
  ul->Close(l);
  if (!strncmp(url, "file://", 7)) memmove(url, url + 7, strlen(url) - 6);
  start_instance(i, url);
  return PP_TRUE;
}
static struct PPP_Instance_1_1 ppp_inst = {DidCreate, DidDestroy, DidChangeView, DidChangeFocus, HandleDocumentLoad};


static void sandbox_probe(void) {
  const char *ifs[] = {"PPB_TCPSocket_Private;0.5", "PPB_TCPSocket_Private;0.4", "PPB_TCPSocket;1.1", "PPB_TCPSocket;1.0", "PPB_UDPSocket;1.2", "PPB_Flash;13.0", "PPB_Flash;12.0", "PPB_Flash_File_ModuleLocal;3", "PPB_FlashFile_ModuleLocal;3", "PPB_Flash_File_FileRef;2", "PPB_Flash_Clipboard;5.0", "PPB_Flash_Menu;0.2", "PPB_Flash_Fullscreen;1.0", "PPB_Instance_Private;0.1", "PPB_HostResolver_Private;0.1", "PPB_NetAddress_Private;1.1", "PPB_Flash_DRM;1.1", "PPB_Flash_MessageLoop;0.1", "PPB_URLLoader;1.0", "PPB_FileIO;1.2", "PPB_FileSystem;1.0", NULL};
  for (int i = 0; ifs[i]; i++) LOG("PROBE iface %s = %p", ifs[i], g_get(ifs[i]));
  int fd = open("/tmp/shimprobe-w", O_CREAT | O_WRONLY, 0600); LOG("PROBE tmp-write fd=%d errno=%d", fd, fd < 0 ? errno : 0); if (fd >= 0) close(fd);
  fd = open("/etc/hosts", O_RDONLY); LOG("PROBE read /etc/hosts fd=%d", fd);
  fd = shm_open("/shimprobe", O_CREAT | O_RDWR, 0600); LOG("PROBE shm_open create fd=%d errno=%d", fd, fd < 0 ? errno : 0);
  fd = shm_open("/shimprobe-nonexist", O_RDWR, 0600); LOG("PROBE shm_open existing-missing errno=%d", errno);
  DIR *d = opendir("/tmp"); LOG("PROBE opendir /tmp=%p", (void *)d);
  int sfd = socket(AF_UNIX, SOCK_STREAM, 0); struct sockaddr_un a = {0}; a.sun_family = AF_UNIX; strcpy(a.sun_path, "/tmp/shimprobe.sock");
  int r = connect(sfd, (struct sockaddr *)&a, sizeof a); LOG("PROBE unix connect r=%d errno=%d (2=ENOENT means allowed-but-absent)", r, errno);
  const char *names[] = {"com.apple.coreservices.launchservicesd", "com.apple.windowserver.active", "com.apple.xpc.launchd.domain.pid.1", "com.apple.system.notification_center", "com.apple.lsd.mapdb", "com.apple.SystemConfiguration.configd", NULL};
  for (int i = 0; names[i]; i++) { mach_port_t p = MACH_PORT_NULL; kern_return_t kr = bootstrap_look_up(bootstrap_port, names[i], &p); LOG("PROBE mach %s kr=%d", names[i], kr); }
  pid_t pid; char *av[] = {"/bin/echo", "x", NULL}; int rc = posix_spawn(&pid, "/bin/echo", NULL, NULL, av, environ); LOG("PROBE spawn /bin/echo rc=%d", rc);
  rc = system("true"); LOG("PROBE system rc=%d", rc);
}
extern char **environ;
__attribute__((visibility("default"))) int32_t PPP_InitializeModule(PP_Module m, PPB_GetInterface g) {
  g_get = g;
  core = g(PPB_CORE_INTERFACE_1_0); g2d = g(PPB_GRAPHICS_2D_INTERFACE_1_1); img = g(PPB_IMAGEDATA_INTERFACE_1_0);
  inst_if = g(PPB_INSTANCE_INTERFACE_1_0); view_if = g(PPB_VIEW_INTERFACE_1_2);
  var_if = g(PPB_VAR_INTERFACE_1_2); url_if = g(PPB_URLUTIL_DEV_INTERFACE_0_7);
  in_if = g(PPB_INPUT_EVENT_INTERFACE_1_0); mouse_if = g(PPB_MOUSE_INPUT_EVENT_INTERFACE_1_1); key_if = g(PPB_KEYBOARD_INPUT_EVENT_INTERFACE_1_2); wheel_if = g(PPB_WHEEL_INPUT_EVENT_INTERFACE_1_0);
  LOG("url_util=%p var=%p", url_if, var_if); LOG("init core=%p g2d=%p img=%p inst=%p view=%p", core, g2d, img, inst_if, view_if);
  if (getenv("SHIM_PROBE")) sandbox_probe();
  return core && g2d && img && inst_if && view_if ? PP_OK : PP_ERROR_NOINTERFACE;
}
__attribute__((visibility("default"))) void PPP_ShutdownModule(void) {}
__attribute__((visibility("default"))) const void *PPP_GetInterface(const char *n) {
  LOG("GetInterface %s", n);
  if (!strcmp(n, PPP_INSTANCE_INTERFACE_1_1)) return &ppp_inst;
  if (!strcmp(n, PPP_INPUT_EVENT_INTERFACE_0_1)) return &ppp_input;
  return NULL;
}
