// Host that loads the converted standalone bundle and calls its (former) main(argc, argv).
#include <dlfcn.h>
#include <stdio.h>
int main(int argc, char **argv) {
  void *h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  if (!h) { fprintf(stderr, "dlopen FAILED: %s\n", dlerror()); return 1; }
  int (*core_main)(int, char **) = dlsym(h, "main");
  if (!core_main) { fprintf(stderr, "no main\n"); return 2; }
  char *args[] = { "Flash Player", argv[2], NULL };
  fprintf(stderr, "calling core main\n");
  return core_main(2, args);
}
