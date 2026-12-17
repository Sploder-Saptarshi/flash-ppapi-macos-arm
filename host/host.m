// Host executable: lives at Flash Player.app/Contents/MacOS/"Flash Player".
// Loads the converted core, hooks NSOpenGLContext flushBuffer to export frames to shared memory.
#import <Cocoa/Cocoa.h>
#import <OpenGL/gl.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <stdatomic.h>
#include "../shared/frame.h"

static FrameShm *g_shm;
static void (*orig_flush)(id, SEL);

static void hooked_flush(id self, SEL _cmd) {
  if (g_shm) {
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

static void hide_windows(NSNotification *n) {
  NSWindow *w = n.object; [w setAlphaValue:0]; [w setIgnoresMouseEvents:YES];
  [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}
int main(int argc, char **argv) {
  // argv: host <core.bundle> <shm path> <swf>
  if (argc < 4) { fprintf(stderr, "usage\n"); return 2; }
  int fd = open(argv[2], O_RDWR | O_CREAT, 0600);
  ftruncate(fd, sizeof(FrameShm));
  g_shm = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  g_shm->magic = FRAME_MAGIC;
  Method m = class_getInstanceMethod([NSOpenGLContext class], @selector(flushBuffer));
  orig_flush = (void *)method_getImplementation(m);
  method_setImplementation(m, (IMP)hooked_flush);
  if (!getenv("FLASH_SHOW"))
    [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidUpdateNotification object:nil queue:nil usingBlock:^(NSNotification *n){ hide_windows(n); }];
  void *h = dlopen(argv[1], RTLD_NOW);
  if (!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 3; }
  int (*cm)(int, char **) = dlsym(h, "main");
  char *a[] = {"Flash Player", argv[3], NULL};
  return cm(2, a);
}
