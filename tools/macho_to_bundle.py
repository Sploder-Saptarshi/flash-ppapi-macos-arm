#!/usr/bin/env python3
"""Convert the arm64 slice of the Flash standalone player (MH_EXECUTE) into a loadable MH_BUNDLE.

Usage: macho_to_bundle.py "Flash Player" out.bundle
Steps: thin to arm64, MH_EXECUTE->MH_BUNDLE, drop PIE, drop LC_MAIN + LC_LOAD_DYLINKER.
The old entry stays reachable as exported symbol `_main`. Re-sign ad hoc afterwards (codesign -s -).
"""
import sys, lief
M = lief.MachO
fat = M.parse(sys.argv[1])
b = next(x for x in fat if x.header.cpu_type == M.Header.CPU_TYPE.ARM64)
b.header.file_type = M.Header.FILE_TYPE.BUNDLE
b.header.remove(M.Header.FLAGS.PIE)
for cmd in list(b.commands):
    if cmd.command in (M.LoadCommand.TYPE.MAIN, M.LoadCommand.TYPE.LOAD_DYLINKER,
                       M.LoadCommand.TYPE.CODE_SIGNATURE):
        b.remove(cmd)

# ---- ExternalInterface patches (see NOTES.md) ----
import struct
CAVE = 0x100002000     # zero slack between load commands and __text (inside executable __TEXT)
SLOT = 0x100b76000     # unused zero-fill tail of __DATA; host stores hook function pointers here after dlopen
def u32(v): return list(struct.pack('<I', v & 0xffffffff))
def adrp(rd, pc, tgt): imm = ((tgt >> 12) - (pc >> 12)) & 0x1fffff; return 0x90000000 | ((imm & 3) << 29) | ((imm >> 2) << 5) | rd
def ldrx(rt, rn, off): return 0xF9400000 | ((off // 8) << 10) | (rn << 5) | rt
def br(r): return 0xD61F0000 | (r << 5)
def bimm(op, pc, tgt): return op | (((tgt - pc) >> 2) & 0x3ffffff)
HOOKS = ["eval", "callout", "addcb", "objid"]
EXTRA = {2: [0xAA1503E2, 0xAA1303E3]}   # addcb hook also gets x21 (player) and x19 (callback node) of its caller as args 3,4
for i, _ in enumerate(HOOKS):
    ex = EXTRA.get(i, []); pc = CAVE + 32 * i + 4 * len(ex); slot = SLOT + 8 * i
    code = b''.join(struct.pack('<I', w) for w in ex)
    b.patch_address(CAVE + 32 * i, list(code) + u32(adrp(16, pc, slot)) + u32(ldrx(16, 16, slot & 0xfff)) + u32(br(16)))
b.patch_address(0x10043aff4, u32(bimm(0x14000000, 0x10043aff4, CAVE)) + u32(0xD503201F))        # _evalJS stub (mov x0,#0; ret) -> hook
b.patch_address(0x1000accf0, u32(bimm(0x94000000, 0x1000accf0, CAVE + 32)))                      # blr host->callOut(xml) -> bl hook
b.patch_address(0x1000ad854, u32(bimm(0x14000000, 0x1000ad854, CAVE + 32)))                      # AS3 call: tail 'br x2' (host vtable+0x440 callOut) -> callout hook (x0=host, x1=xml)
b.patch_address(0x1000ad618, u32(bimm(0x94000000, 0x1000ad618, CAVE + 64)))                      # blr host->addCallback(name) -> bl hook
b.patch_address(0x1000acc8c, u32(0x52800021))                                                   # ExternalInterface.available: mov w1,#0 -> #1

# ExternalInterface script-access gate (FUN_100377820: page-domain/sandbox check that always fails for the standalone core): every call site in the
# EI natives -> "mov x0,#1".  Each site is verified to be a bl to the gate before patching.
for site in (0x1000ac44c, 0x1000acc38, 0x1000acccc, 0x1000acd08, 0x1000ace5c):
    ins = struct.unpack('<I', bytes(b.get_content_from_virtual_address(site, 4)))[0]
    assert (ins & 0xFC000000) == 0x94000000 and (site + (((ins & 0x3ffffff) ^ 0x2000000) - 0x2000000) * 4) == 0x100377820, hex(site)
    b.patch_address(site, u32(0xD2800020))
b.patch_address(0x1000ad588, u32(0xD2800020) + u32(0xD65F03C0))   # FUN_1000ad588 (tail-calls the gate, AS3 EI) -> mov x0,#1; ret
# ExternalInterface.objectID (native idx 1, was "return undefined" at 0x1000ad2f4): conditional cave; hook slot 3 returns the embed id (core heap string) or NULL
C2 = CAVE + 128
assert all(v == 0 for v in b.get_content_from_virtual_address(C2, 96)), "cave2 not free"
RET = 0x1000ad378
def bc(op, pc, tgt): return op | ((((tgt - pc) >> 2) & 0x7ffff) << 5)
w = [0xF9401E68, 0xF100051F, None, 0xAA1303E0, adrp(16, C2 + 16, SLOT + 24), ldrx(16, 16, (SLOT + 24) & 0xfff), 0xD63F0200, None,
     0xAA0003E2, 0xF9400274, 0xAA1403E0, bimm(0x94000000, C2 + 44, 0x10034f284), 0xAA0003E3, 0x9100A260, 0xAA1403E1,
     bimm(0x94000000, C2 + 60, 0x1002a5ff0), bimm(0x14000000, C2 + 64, RET), 0x52800148, 0xF9001668, bimm(0x14000000, C2 + 76, RET)]
orig = C2 + 4 * 17
w[2] = bc(0x54000001, C2 + 8, orig); w[7] = bc(0xB4000000, C2 + 28, orig)
b.patch_address(C2, [x for v in w for x in u32(v)])
b.patch_address(0x1000ad2f4, u32(bimm(0x14000000, 0x1000ad2f4, C2)))
b.patch_address(0x1000ad580, u32(bimm(0x14000000, 0x1000ad580, CAVE + 96)))   # AS3 ExternalInterface._objectID native (returned NULL) -> objid hook (returns core-heap char*)
b.patch_address(0x1000ad868, u32(0xD2800020) + u32(0xD65F03C0))   # AS3 ExternalInterface.available native helper (FUN_10036b628(); return 0) -> mov x0,#1; ret
b.write(sys.argv[2])
print("wrote", sys.argv[2])

