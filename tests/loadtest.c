#include <dlfcn.h>
#include <stdio.h>
int main(int argc, char **argv) {
  void *h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  if (!h) { printf("dlopen FAILED: %s\n", dlerror()); return 1; }
  printf("dlopen OK\n");
  void *m = dlsym(h, "main");
  printf("dlsym(main) = %p\n", m);
  return m ? 0 : 2;
}
