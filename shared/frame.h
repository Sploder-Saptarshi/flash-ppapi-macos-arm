#pragma once
#include <stdint.h>
#include <stdatomic.h>
#define FRAME_MAGIC 0x46524d31u
#define FRAME_MAXW 2048
#define FRAME_MAXH 1536
typedef struct {
  uint32_t magic, w, h, stride;
  _Atomic uint32_t seq;
  uint32_t pad[11];
  uint8_t pixels[2][FRAME_MAXW * FRAME_MAXH * 4];
} FrameShm;
