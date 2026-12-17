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
#include <time.h>
#include "ppapi/c/pp_errors.h"
#include "ppapi/c/ppb.h"
#include "ppapi/c/ppb_core.h"
#include "ppapi/c/ppb_graphics_2d.h"
#include "ppapi/c/ppb_image_data.h"
#include "ppapi/c/ppb_instance.h"
#include "ppapi/c/ppb_view.h"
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
#define LOG(...) do { if (!logf_) logf_ = fopen(getenv("SHIM_LOG") ? getenv("SHIM_LOG") : "/tmp/shim.log", "a"); if (logf_) { fprintf(logf_, __VA_ARGS__); fputc('\n', logf_); fflush(logf_); } } while (0)

static struct {
  PP_Instance inst; PP_Resource g; struct PP_Size size; pid_t child; FrameShm *shm;
  uint32_t last_seq; int flushing; char shmpath[PATH_MAX]; int active;
} S;

static void tick(void *u, int32_t r);
static void schedule(int ms) { core->CallOnMainThread(ms, PP_MakeCompletionCallback(tick, NULL), 0); }

static void flushed(void *u, int32_t r) { S.flushing = 0; }

static double now_s(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static double t0; static uint32_t seq0, delivered;
static void tick(void *u, int32_t r) {
  if (!S.active) return;
  if (S.shm) { double t=now_s(); if (!t0) { t0=t; seq0=atomic_load(&S.shm->seq);} else if (t-t0>=2) { uint32_t q=atomic_load(&S.shm->seq); LOG("FPS core=%.1f delivered=%.1f", (q-seq0)/(t-t0), delivered/(t-t0)); t0=t; seq0=q; delivered=0; } }
  if (!S.shm) {
    int fd = open(S.shmpath, O_RDWR);
    if (fd >= 0) { S.shm = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0); close(fd); if (S.shm == MAP_FAILED) S.shm = NULL; }
  }
  if (S.shm && S.g && !S.flushing) {
    uint32_t seq = atomic_load(&S.shm->seq);
    if (seq != S.last_seq && S.shm->w && S.shm->h) {
      S.last_seq = seq;
      uint32_t w = S.shm->w, h = S.shm->h, stride = S.shm->stride;
      const uint8_t *src = S.shm->pixels[seq & 1];
      struct PP_Size sz = {S.size.width, S.size.height};
      PP_Resource im = img->Create(S.inst, img->GetNativeImageDataFormat(), &sz, PP_FALSE);
      struct PP_ImageDataDesc d;
      if (im && img->Describe(im, &d)) {
        uint8_t *dst = img->Map(im);
        uint32_t cw = w < (uint32_t)sz.width ? w : (uint32_t)sz.width, ch = h < (uint32_t)sz.height ? h : (uint32_t)sz.height;
        for (uint32_t y = 0; y < ch; y++)  // GL is bottom-up
          memcpy(dst + (size_t)y * d.stride, src + (size_t)(h - 1 - y) * stride, (size_t)cw * 4);
        g2d->ReplaceContents(S.g, im);
        S.flushing = 1; delivered++;
        if (g2d->Flush(S.g, PP_MakeCompletionCallback(flushed, NULL)) != PP_OK_COMPLETIONPENDING) S.flushing = 0;
      }
      core->ReleaseResource(im);
    }
  }
  schedule(4);
}

static void bundle_path(char *out) {
  Dl_info di; dladdr((void *)&bundle_path, &di);
  char p[PATH_MAX]; strncpy(p, di.dli_fname, sizeof p - 1); p[sizeof p - 1] = 0;
  snprintf(out, PATH_MAX, "%s/../Resources/host/Flash Player.app/Contents/MacOS", dirname(p));
}

static PP_Bool DidCreate(PP_Instance i, uint32_t argc, const char *argn[], const char *argv[]) {
  const char *src = NULL;
  for (uint32_t k = 0; k < argc; k++) if (!strcasecmp(argn[k], "src")) src = argv[k];
  LOG("DidCreate src=%s", src ? src : "(null)");
  S.inst = i; S.active = 1; S.last_seq = 0;
  snprintf(S.shmpath, sizeof S.shmpath, "/tmp/flashshim-%d-%d", getpid(), (int)i);
  unlink(S.shmpath);
  if (src && !strncmp(src, "file://", 7)) src += 7;
  char mac[PATH_MAX]; bundle_path(mac);
  char exe[PATH_MAX], coreb[PATH_MAX];
  snprintf(exe, sizeof exe, "%s/Flash Player", mac);
  snprintf(coreb, sizeof coreb, "%s/core.bundle", mac);
  char *args[] = {exe, coreb, S.shmpath, (char *)(src ? src : ""), NULL};
  int rc = posix_spawn(&S.child, exe, NULL, NULL, args, environ);
  LOG("spawn %s rc=%d pid=%d", exe, rc, (int)S.child);
  schedule(4);
  return PP_TRUE;
}
static void DidDestroy(PP_Instance i) {
  S.active = 0; if (S.child > 0) { kill(S.child, SIGTERM); S.child = 0; }
  if (S.shm) { munmap(S.shm, sizeof(FrameShm)); S.shm = NULL; }
  unlink(S.shmpath);
}
static void DidChangeView(PP_Instance i, PP_Resource view) {
  struct PP_Rect r; if (!view_if->GetRect(view, &r)) return;
  LOG("view %dx%d", r.size.width, r.size.height);
  if (S.g && r.size.width == S.size.width && r.size.height == S.size.height) return;
  if (S.g) core->ReleaseResource(S.g);
  S.size = r.size;
  S.g = g2d->Create(i, &S.size, PP_TRUE);
  inst_if->BindGraphics(i, S.g);
}
static void DidChangeFocus(PP_Instance i, PP_Bool f) {}
static PP_Bool HandleDocumentLoad(PP_Instance i, PP_Resource l) { return PP_FALSE; }
static struct PPP_Instance_1_1 ppp_inst = {DidCreate, DidDestroy, DidChangeView, DidChangeFocus, HandleDocumentLoad};

__attribute__((visibility("default"))) int32_t PPP_InitializeModule(PP_Module m, PPB_GetInterface g) {
  g_get = g;
  core = g(PPB_CORE_INTERFACE_1_0); g2d = g(PPB_GRAPHICS_2D_INTERFACE_1_1); img = g(PPB_IMAGEDATA_INTERFACE_1_0);
  inst_if = g(PPB_INSTANCE_INTERFACE_1_0); view_if = g(PPB_VIEW_INTERFACE_1_2);
  LOG("init core=%p g2d=%p img=%p inst=%p view=%p", core, g2d, img, inst_if, view_if);
  return core && g2d && img && inst_if && view_if ? PP_OK : PP_ERROR_NOINTERFACE;
}
__attribute__((visibility("default"))) void PPP_ShutdownModule(void) {}
__attribute__((visibility("default"))) const void *PPP_GetInterface(const char *n) {
  LOG("GetInterface %s", n);
  if (!strcmp(n, PPP_INSTANCE_INTERFACE_1_1)) return &ppp_inst;
  return NULL;
}
