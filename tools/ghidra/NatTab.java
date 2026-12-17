// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class NatTab extends GhidraScript {
  public void run() throws Exception {
    Address base = toAddr("100a69b48");
    for (int i=0;i<0x49;i++) {
      Address e = base.add(i*16);
      int id = currentProgram.getMemory().getInt(e);
      long p = currentProgram.getMemory().getLong(e.add(8));
      println(String.format("ENT %d id=%d (0x%x) ptr=%x", i, id, id, p));
      if (id==14 || id==0x0e || id==100 || id==200) {
        Address t = toAddr(p);
        for (int k=0;k<24;k++) {
          long q = currentProgram.getMemory().getLong(t.add(k*8));
          Function f = getFunctionAt(toAddr(q));
          println(String.format("   [%d] %x %s", k, q, f==null?"":f.getName()));
        }
      }
    }
  }
}
