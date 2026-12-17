// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.mem.*;
public class FindPtr extends GhidraScript {
  public void run() throws Exception {
    String[] ts = System.getenv("TGT").split(",");
    Memory m = currentProgram.getMemory();
    for (MemoryBlock b : m.getBlocks()) {
      if (!b.isInitialized() || b.getName().contains("text") || b.getName().contains("stub")) continue;
      long s = b.getStart().getOffset(), e = b.getEnd().getOffset();
      for (long a = (s + 7) & ~7L; a + 8 <= e; a += 8) {
        long v = m.getLong(toAddr(a));
        long lo = v & 0xFFFFFFFFFL;
        for (String t : ts) { long tv = Long.parseLong(t, 16); if (lo == tv || v == tv) println(String.format("PTR %s @ %x (%s) raw=%x", t, a, b.getName(), v)); }
      }
    }
  }
}
