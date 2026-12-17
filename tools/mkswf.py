#!/usr/bin/env python3
"""Write a minimal SWF (solid background colour, 400x300) : mkswf.py out.swf R G B"""
import struct, sys
out, r, g, b = sys.argv[1], *map(int, sys.argv[2:5])
nb = 15; w, h = 400 * 20, 300 * 20
bits = format(nb - 1, '05b')[-5:] if False else format(nb, '05b') + ''.join(format(v, '0%db' % nb) for v in (0, w, 0, h))
bits += '0' * (-len(bits) % 8)
rect = int(bits, 2).to_bytes(len(bits) // 8, 'big')
body = rect + struct.pack('<HH', 24 << 8, 1)
body += struct.pack('<HBBB', (9 << 6) | 3, r, g, b) + struct.pack('<H', 1 << 6) + struct.pack('<H', 0)
open(out, 'wb').write(b'FWS' + bytes([10]) + struct.pack('<I', 8 + len(body)) + body)
