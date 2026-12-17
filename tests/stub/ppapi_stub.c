// Minimal arm64 PPAPI plugin: logs every PPP entry so we can prove Electron loads native arm64 plugins.
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <unistd.h>
typedef const void *(*PPB_GetInterface)(const char *);
static void L(const char *fmt, const char *a) {
  const char *p = getenv("STUB_LOG"); if (!p) p = "/tmp/ppapi_stub.log";
  FILE *f = fopen(p, "a"); if (!f) return;
  fprintf(f, "[pid %d] ", (int)getpid()); fprintf(f, fmt, a); fputc('\n', f); fclose(f);
}
__attribute__((visibility("default"))) int32_t PPP_InitializeModule(int32_t module, PPB_GetInterface get) {
  L("PPP_InitializeModule %s", get ? "ok" : "null");
  const char *want[] = {"PPB_Core;1.0", "PPB_Instance;1.0", "PPB_Var;1.2", "PPB_Graphics2D;1.1", "PPB_URLLoader;1.0"};
  for (int i = 0; i < 5; i++) L(get && get(want[i]) ? "  browser has %s" : "  browser MISSING %s", want[i]);
  return 0;
}
__attribute__((visibility("default"))) void PPP_ShutdownModule(void) { L("PPP_ShutdownModule%s", ""); }
__attribute__((visibility("default"))) const void *PPP_GetInterface(const char *name) { L("PPP_GetInterface %s", name); return NULL; }
