#pragma once
#include <stdint.h>
#include <stdatomic.h>
#define FRAME_MAGIC 0x46524d32u
#define FRAME_MAXW 2048
#define FRAME_MAXH 1536
#define RING_N 256
enum { EV_MDOWN = 1, EV_MUP, EV_MMOVE, EV_WHEEL, EV_KDOWN, EV_KUP, EV_MLEAVE };
typedef struct { int32_t type, a, b, c, d; } InEv;  // mouse: a=x b=y c=button d=mods; wheel: a=dx*100 b=dy*100; key: a=VK d=mods
/* ExternalInterface mailboxes.  out: core thread -> page JS (blocking request/response); in: page JS -> registered AS callback */
#define EI_BUF 262144
enum { M_EI_REQ = 20, M_EI_RSP = 21, M_EI_IN = 22, M_EI_INRSP = 23 };  /* broker<->shim messages (see broker.c) */
enum { EIK_EVAL = 1, EIK_CALLOUT = 2, EIK_ADDCB = 3, EIK_OBJID = 4 };
typedef struct {
  _Atomic uint32_t req_seq, rsp_seq; uint32_t req_kind, req_len, rsp_len, rsp_ok;
  _Atomic uint32_t in_seq, in_rsp_seq; uint32_t in_len, in_rsp_len, in_ok;
  char objid[128];
  char req[EI_BUF], rsp[EI_BUF], in_req[EI_BUF], in_rsp[EI_BUF];
} EiBox;
typedef struct {
  uint32_t magic, w, h, stride;          // frame geometry (written by host)
  _Atomic uint32_t seq;                  // frame counter (host)
  uint32_t view_w, view_h;               // plugin view size (written by plugin)
  _Atomic uint32_t in_head, in_tail;     // input ring (plugin produces, host consumes)
  uint32_t want_w, want_h;  /* plugin view size requested by the embedder (host resizes the core window) */
  uint32_t pad[5];
  InEv ring[RING_N];
  uint8_t pixels[2][FRAME_MAXW * FRAME_MAXH * 4];
  EiBox ei;
} FrameShm;
