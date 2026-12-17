/* flash-broker: runs OUTSIDE the Chromium plugin sandbox.  The sandboxed Pepper plugin (shim) cannot exec, open files, use shm or
   unix sockets, so it connects here over loopback TCP (PPB_TCPSocket_Private).  Per connection the broker spawns the native arm64
   host (Flash Player.app copy running the converted core), relays frames out and input/resize in.  Usage: flash-broker <MacOS-dir> [port]
   Protocol (little-endian): u32 type, u32 len, payload.  C->B: 1 HELLO{w,h,urlLen,ckLen,url,ck} 2 INPUT{InEv} 3 RESIZE{w,h};
   B->C: 10 FRAME{w,h,top-down BGRA}. */
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include "../shared/frame.h"
extern char **environ;
static char g_dir[4096];
static int g_ctr;
enum { M_HELLO = 1, M_INPUT = 2, M_RESIZE = 3, M_FRAME = 10 };
static int send_all(int fd, const void *b, size_t n) { size_t o = 0; while (o < n) { ssize_t r = send(fd, (const char *)b + o, n - o, 0); if (r < 0 && (errno == EAGAIN || errno == EINTR)) { usleep(200); continue; } if (r <= 0) return -1; o += (size_t)r; } return 0; }

static int read_full(int fd, void *b, size_t n) { size_t o = 0; while (o < n) { ssize_t r = recv(fd, (char *)b + o, n - o, 0); if (r <= 0) return -1; o += (size_t)r; } return 0; }

static void *client(void *arg) {
  int fd = (int)(intptr_t)arg; pid_t child = 0; char shmpath[256] = ""; FrameShm *shm = NULL; uint8_t *sb = NULL, *rb = NULL;
  int one = 1; setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
  uint32_t hd[2]; if (read_full(fd, hd, 8) || hd[0] != M_HELLO || hd[1] < 16 || hd[1] > 20000) goto done;
  uint8_t *hello = malloc(hd[1] + 1); if (read_full(fd, hello, hd[1])) { free(hello); goto done; }
  uint32_t w, h, ul, cl; memcpy(&w, hello, 4); memcpy(&h, hello + 4, 4); memcpy(&ul, hello + 8, 4); memcpy(&cl, hello + 12, 4);
  if (16 + (size_t)ul + cl > hd[1]) { free(hello); goto done; }
  char url[8192], ck[4096]; if (ul >= sizeof url || cl >= sizeof ck) { free(hello); goto done; }
  memcpy(url, hello + 16, ul); url[ul] = 0; memcpy(ck, hello + 16 + ul, cl); ck[cl] = 0; free(hello);
  int id = __sync_fetch_and_add(&g_ctr, 1);
  snprintf(shmpath, sizeof shmpath, "/tmp/flashbroker-%d-%d", getpid(), id); unlink(shmpath);
  char exe[4200], core[4200]; snprintf(exe, sizeof exe, "%s/Flash Player", g_dir); snprintf(core, sizeof core, "%s/core.bundle", g_dir);
  size_t ne = 0; while (environ[ne]) ne++;
  char **env = calloc(ne + 4, sizeof *env); memcpy(env, environ, ne * sizeof *env);
  char e1[4300], e2[300], e3[4200]; snprintf(e1, sizeof e1, "FLASH_CORE=%s", core); snprintf(e2, sizeof e2, "FLASH_SHM=%s", shmpath);
  size_t k = ne; env[k++] = e1; env[k++] = e2; if (*ck) { snprintf(e3, sizeof e3, "FLASH_COOKIE_DIR=%s", ck); env[k++] = e3; }
  char *args[] = {exe, url, NULL};
  int rc = posix_spawn(&child, exe, NULL, NULL, args, env); free(env);
  fprintf(stderr, "[broker] client %d spawn rc=%d pid=%d url=%s %ux%u\n", id, rc, (int)child, url, w, h);
  if (rc) goto done;
  for (int i = 0; i < 4000 && !shm; i++) { int sfd = open(shmpath, O_RDWR); if (sfd >= 0) { void *m = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, sfd, 0); close(sfd); if (m != MAP_FAILED) shm = m; } if (!shm) usleep(5000); }
  if (!shm) goto done;
  shm->want_w = w; shm->want_h = h;
  size_t scap = 8 + 8 + (size_t)FRAME_MAXW * FRAME_MAXH * 4; sb = malloc(scap); size_t slen = 0, soff = 0; uint32_t last = 0;
  size_t rcap = EI_BUF + 64; rb = malloc(rcap); size_t rl = 0; uint32_t ei_handled = 0, in_pend_shim = 0, in_pend_core = 0, in_ctr = 0; int in_pend = 0;
  for (;;) {
    struct pollfd p = {fd, POLLIN | (soff < slen ? POLLOUT : 0), 0};
    int pr = poll(&p, 1, 3);
    if (pr > 0 && (p.revents & (POLLERR | POLLHUP | POLLNVAL))) break;
    if (pr > 0 && (p.revents & POLLIN)) {
      ssize_t r = recv(fd, rb + rl, rcap - rl, 0); if (r <= 0) break; rl += (size_t)r;
      for (;;) {
        if (rl < 8) break; uint32_t t, n; memcpy(&t, rb, 4); memcpy(&n, rb + 4, 4); if (n > rcap - 8) goto done;
        if (rl < 8 + n) break;
        if (t == M_INPUT && n == sizeof(InEv)) { uint32_t hh = atomic_load(&shm->in_head); if (hh - atomic_load(&shm->in_tail) < RING_N) { memcpy(&shm->ring[hh % RING_N], rb + 8, n); atomic_store(&shm->in_head, hh + 1); } }
        else if (t == M_RESIZE && n == 8) { uint32_t v[2]; memcpy(v, rb + 8, 8); shm->want_w = v[0]; shm->want_h = v[1]; }
        else if (t == M_EI_RSP && n >= 8) { uint32_t seq, ok; memcpy(&seq, rb + 8, 4); memcpy(&ok, rb + 12, 4); size_t dl = n - 8; if (dl >= EI_BUF) dl = EI_BUF - 1; memcpy(shm->ei.rsp, rb + 16, dl); shm->ei.rsp[dl] = 0; shm->ei.rsp_len = (uint32_t)dl; shm->ei.rsp_ok = ok; atomic_store(&shm->ei.rsp_seq, seq); }
        else if (t == M_EI_IN && n >= 4) { memcpy(&in_pend_shim, rb + 8, 4); size_t dl = n - 4; if (dl >= EI_BUF) dl = EI_BUF - 1; memcpy(shm->ei.in_req, rb + 12, dl); shm->ei.in_req[dl] = 0; shm->ei.in_len = (uint32_t)dl; shm->ei.in_ok = 0; in_pend_core = ++in_ctr + 0x40000000u; in_pend = 1; atomic_store(&shm->ei.in_seq, in_pend_core); }
        memmove(rb, rb + 8 + n, rl - 8 - n); rl -= 8 + n;
      }
    }
    if (soff < slen) { ssize_t r = send(fd, sb + soff, slen - soff, 0); if (r < 0 && errno != EAGAIN) break; if (r > 0) soff += (size_t)r; }
    if (soff >= slen) {
      uint32_t seq = atomic_load(&shm->seq);
      if (seq != last && shm->w && shm->h) {
        last = seq; uint32_t fw = shm->w, fh = shm->h, st = shm->stride; const uint8_t *src = shm->pixels[seq & 1];
        uint32_t type = M_FRAME, len = 8 + fw * fh * 4; memcpy(sb, &type, 4); memcpy(sb + 4, &len, 4); memcpy(sb + 8, &fw, 4); memcpy(sb + 12, &fh, 4);
        for (uint32_t y = 0; y < fh; y++) memcpy(sb + 16 + (size_t)y * fw * 4, src + (size_t)(fh - 1 - y) * st, (size_t)fw * 4);
        slen = 16 + (size_t)fw * fh * 4; soff = 0;
        ssize_t r = send(fd, sb, slen, 0); if (r < 0 && errno != EAGAIN) break; if (r > 0) soff = (size_t)r;
      }
    }
    if (soff >= slen) {  /* ExternalInterface forwarding (only between frames so the stream stays intact) */
      uint32_t rq = atomic_load(&shm->ei.req_seq);
      if (rq != ei_handled) {
        ei_handled = rq; size_t dl = strnlen(shm->ei.req, EI_BUF - 1); uint32_t kind = shm->ei.req_kind, hdr[4] = {M_EI_REQ, (uint32_t)(8 + dl + 1), rq, kind};
        uint8_t *m = malloc(16 + dl + 1); memcpy(m, hdr, 16); memcpy(m + 16, shm->ei.req, dl); m[16 + dl] = 0;
        int e = send_all(fd, m, 16 + dl + 1); free(m); if (e) break;
      }
      if (in_pend && atomic_load(&shm->ei.in_rsp_seq) == in_pend_core) {
        in_pend = 0; size_t dl = shm->ei.in_ok ? strnlen(shm->ei.in_rsp, EI_BUF - 1) : 0; uint32_t hdr[4] = {M_EI_INRSP, (uint32_t)(8 + dl), in_pend_shim, shm->ei.in_ok};
        uint8_t *m = malloc(16 + dl); memcpy(m, hdr, 16); if (dl) memcpy(m + 16, shm->ei.in_rsp, dl);
        int e = send_all(fd, m, 16 + dl); free(m); if (e) break;
      }
    }
    if (waitpid(child, NULL, WNOHANG) == child) { child = 0; break; }
  }
done:
  fprintf(stderr, "[broker] client done\n");
  if (child > 0) { kill(child, SIGTERM); waitpid(child, NULL, 0); }
  if (shm) munmap(shm, sizeof(FrameShm)); if (*shmpath) unlink(shmpath); free(sb); free(rb); close(fd); return NULL;
}

int main(int argc, char **argv) {
  const char *dir = getenv("FLASH_HOST_DIR"); int ai = 1;
  if (!dir) { if (argc < 2) { fprintf(stderr, "usage: flash-broker <MacOS-dir of Flash Player.app> [port]   (or FLASH_HOST_DIR=... flash-broker [port])\n"); return 2; } dir = argv[1]; ai = 2; }
  snprintf(g_dir, sizeof g_dir, "%s", dir); int port = argc > ai ? atoi(argv[ai]) : 47625;
  signal(SIGPIPE, SIG_IGN);
  int ls = socket(AF_INET, SOCK_STREAM, 0), one = 1; setsockopt(ls, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
  struct sockaddr_in a = {0}; a.sin_family = AF_INET; a.sin_port = htons((uint16_t)port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  if (bind(ls, (struct sockaddr *)&a, sizeof a) || listen(ls, 16)) { perror("bind/listen"); return 1; }
  fprintf(stderr, "[broker] listening on 127.0.0.1:%d host dir %s\n", port, g_dir);
  for (;;) { int c = accept(ls, NULL, NULL); if (c < 0) continue; pthread_t t; pthread_create(&t, NULL, client, (void *)(intptr_t)c); pthread_detach(t); }
}
