#!/usr/bin/env python3
"""Control-test SWF (AS2, hand-assembled): arrow keys move a green square (held: 4px/frame via Key.isDown; each press: 20px via Key listener), Space enlarges it,
mouse button down turns it red, a blue 20px marker follows the mouse.  usage: mkswf_ctrl.py out.swf"""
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
def func(body): return act(0x9B, b'\0' + struct.pack('<H', 0) + struct.pack('<H', len(body))) + body
def if_(cond, body): return cond + NOT + act(0x9D, struct.pack('<h', len(body))) + body
def keydown(code): return callm(getvar('Key'), 'isDown', [n(code)], pop=False)
def move(var, code, d): return if_(keydown(code), setvar(var, getvar(var) + n(abs(d)) + (ADD if d > 0 else SUB)))
sq, mk, root = getvar('sq'), getvar('mk'), getvar('_root')
def rect(mc, px, py, size, col):
    c = callm(mc, 'clear') + callm(mc, 'beginFill', [col]) + callm(mc, 'moveTo', [px, py])
    for (dx, dy) in ((1, 0), (1, 1), (0, 1), (0, 0)):
        c += callm(mc, 'lineTo', [px + (size if dx else b'') + (ADD if dx else b''), py + (size if dy else b'') + (ADD if dy else b'')])
    return c + callm(mc, 'endFill')
frame = (setvar('c', n(43520) + getvar('pressed') + n(16668160) + MUL + ADD) + setvar('sz', n(40) + keydown(32) + n(40) + MUL + ADD)
         + move('x', 37, -4) + move('x', 39, 4) + move('y', 38, -4) + move('y', 40, 4)
         + rect(sq, getvar('x'), getvar('y'), getvar('sz'), getvar('c'))
         + rect(mk, getvar('_xmouse'), getvar('_ymouse'), n(20), n(255)))
EQ = act(0x49)
def kd(code, var, d): return if_(callm(getvar('Key'), 'getCode', [], pop=False) + n(code) + EQ, setvar(var, getvar(var) + n(abs(d)) + (ADD if d > 0 else SUB)))
onkey = kd(37, 'x', -20) + kd(39, 'x', 20) + kd(38, 'y', -20) + kd(40, 'y', 20)   # discrete steps via Key listener too
prog = (setvar('x', n(100)) + setvar('y', n(100)) + setvar('pressed', n(0))
        + callm(root, 'createEmptyMovieClip', [s('sq'), n(1)]) + callm(root, 'createEmptyMovieClip', [s('mk'), n(2)])
        + root + s('onEnterFrame') + func(frame) + act(0x4F)
        + root + s('onMouseDown') + func(setvar('pressed', n(1))) + act(0x4F)
        + root + s('onKeyDown') + func(onkey) + act(0x4F) + callm(getvar('Key'), 'addListener', [root])
        + root + s('onMouseUp') + func(setvar('pressed', n(0))) + act(0x4F))
def rectb(x0, x1, y0, y1, nb):
    bits = [(nb >> (4 - i)) & 1 for i in range(5)]
    for v in (x0, x1, y0, y1): bits += [(v >> (nb - 1 - i)) & 1 for i in range(nb)]
    bits += [0] * (-len(bits) % 8)
    return bytes(int(''.join(map(str, bits[i:i + 8])), 2) for i in range(0, len(bits), 8))
body = tag(9, b'\xff\xff\xff') + tag(12, prog + b'\0') + tag(1, b'') + tag(0, b'')
data = rectb(0, 8000, 0, 6000, 14) + struct.pack('<HH', 30 << 8, 1) + body
open(sys.argv[1], 'wb').write(b'FWS' + bytes([8]) + struct.pack('<I', 8 + len(data)) + data)
