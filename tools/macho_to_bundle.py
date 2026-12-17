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
b.write(sys.argv[2])
print("wrote", sys.argv[2])
