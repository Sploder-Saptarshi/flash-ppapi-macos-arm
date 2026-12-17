#!/usr/bin/env python3
"""ExternalInterface probe (AS2): draws green if ExternalInterface.available, calls ExternalInterface.call("hello", 42) and getURL("javascript:..."); square blue when call returned non-null.
usage: mkswf_ei.py out.swf  (derived from cookie test)
"""
"""Cookie-test SWF (AS2): loadVariables() from http://127.0.0.1:8099/check; the server answers ok=1 only if the request carried
the cookie sid=electron123 (set in the Electron session).  Square is red until ok=1 arrives, then green.  usage: mkswf_cookie.py out.swf"""
import struct, sys
def tag(code, body):
    return (struct.pack('<H', code << 6 | len(body)) + body) if len(body) < 63 else struct.pack('<HI', code << 6 | 63, len(body)) + body
def act(code, body=b''):
    return bytes([code]) + (struct.pack('<H', len(body)) + body if code >= 0x80 else b'')
def s(v): return act(0x96, b'\x00' + v.encode() + b'\0')
def n(v): return act(0x96, b'\x07' + struct.pack('<i', v))
def getvar(name): return s(name) + act(0x1C)
def setvar(name, valcode): return s(name) + valcode + act(0x1D)
ADD, SUB, MUL, POP, NOT, CALLM = act(0x0A), act(0x0B), act(0x0C), act(0x17), act(0x12), act(0x52)
def callm(obj, name, args=(), pop=True):
    c = b''.join(reversed(list(args))) + n(len(args)) + obj + s(name) + CALLM
    return c + (POP if pop else b'')
def func(body, params=()):
    hdr = b'\0' + struct.pack('<H', len(params)) + b''.join(p.encode() + b'\0' for p in params)
    return act(0x9B, hdr + struct.pack('<H', len(body))) + body
RET = act(0x3E)
NULL = act(0x96, b'\x02')
def if_(cond, body): return cond + NOT + act(0x9D, struct.pack('<h', len(body))) + body
sq, root = getvar('sq'), getvar('_root')
def rect(mc, px, py, size, col):
    c = callm(mc, 'clear') + callm(mc, 'beginFill', [col]) + callm(mc, 'moveTo', [px, py])
    for (dx, dy) in ((1, 0), (1, 1), (0, 1), (0, 0)):
        c += callm(mc, 'lineTo', [px + (size if dx else b'') + (ADD if dx else b''), py + (size if dy else b'') + (ADD if dy else b'')])
    return c + callm(mc, 'endFill')
GETURL2 = act(0x9A, b'\xC0')
GETMEMBER = act(0x4E)
def ei(): return getvar('flash') + s('external') + GETMEMBER + s('ExternalInterface') + GETMEMBER
frame = (rect(sq, n(50), n(50), n(100), getvar('c')))
prog = (setvar('c', n(16711680))
        + setvar('av', ei() + s('available') + GETMEMBER)
        + if_(getvar('av'), setvar('c', n(65280)))
        + setvar('rv', callm(ei(), 'call', [s('hello'), n(42)], pop=False))
        + if_(getvar('rv'), setvar('c', n(255)))
        + setvar('nf', n(1) + n(14) + n(2) + s('ASnative') + act(0x3D))
        + callm(ei(), 'call', [s('objid'), n(0) + getvar('nf') + s('') + CALLM])
        + callm(ei(), 'addCallback', [s('fromJS'), NULL, func(setvar('c', n(16776960)) + getvar('v') + n(2) + MUL + RET, ['v'])])
        + callm(root, 'createEmptyMovieClip', [s('sq'), n(1)]) + root + s('onEnterFrame') + func(frame) + act(0x4F)
        + s("javascript:document.title='EIPROBE'") + s('') + GETURL2)
def rectb(x0, x1, y0, y1, nb):
    bits = [(nb >> (4 - i)) & 1 for i in range(5)]
    for v in (x0, x1, y0, y1): bits += [(v >> (nb - 1 - i)) & 1 for i in range(nb)]
    bits += [0] * (-len(bits) % 8)
    return bytes(int(''.join(map(str, bits[i:i + 8])), 2) for i in range(0, len(bits), 8))
body = tag(9, b'\xff\xff\xff') + tag(12, prog + b'\0') + tag(1, b'') + tag(0, b'')
data = rectb(0, 8000, 0, 6000, 14) + struct.pack('<HH', 30 << 8, 1) + body
open(sys.argv[1], 'wb').write(b'FWS' + bytes([8]) + struct.pack('<I', 8 + len(data)) + data)
