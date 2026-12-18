#include <stdio.h>
#include <string.h>
#include <sys/shm.h>
int main(void) {
  int id = shmget(0x53414e44, 0, 0444); if (id < 0) { perror("shmget"); return 1; }
  unsigned char *p = shmat(id, 0, SHM_RDONLY); if (p == (void *)-1) { perror("shmat"); return 1; }
  printf("header: %02x%02x%02x%02x %02x%02x%02x%02x  byte@0xa010=%02x\n", p[3],p[2],p[1],p[0],p[7],p[6],p[5],p[4], p[0xa010]);
  for (int off = 0; off < 0xfc10; off += 16) { int nz = 0; for (int i = 0; i < 16; i++) nz |= p[off + i];
    if (nz) { printf("%05x: ", off); for (int i = 0; i < 16; i++) printf("%02x ", p[off + i]); printf(" |"); for (int i = 0; i < 16; i++) putchar(p[off+i] >= 32 && p[off+i] < 127 ? p[off+i] : '.'); printf("|\n"); } }
  return 0; }
