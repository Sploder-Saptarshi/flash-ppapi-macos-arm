#!/usr/bin/env python3
"""Extract the x86_64 Pepper Flash Mach-O from Adobe's PepperFlashPlayer.plugin.lzma.

The file is a raw LZMA1 stream (lc=3 lp=0 pb=2, 64MiB dict) starting at byte 16,
decoding to a serialized bundle tree that embeds the Mach-O bundle.
Usage: extract_ppapi.py PepperFlashPlayer.plugin.lzma out_macho
"""
import lzma, sys
src, dst = sys.argv[1:3]
d = open(src, "rb").read()
filt = [{"id": lzma.FILTER_LZMA1, "dict_size": 1 << 26, "lc": 3, "lp": 0, "pb": 2}]
out = lzma.LZMADecompressor(format=lzma.FORMAT_RAW, filters=filt).decompress(d[16:])
i = out.index(b"\xcf\xfa\xed\xfe")
open(dst, "wb").write(out[i:])
print("wrote", dst, len(out) - i, "bytes")
