// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class Disasm extends GhidraScript {
  public void run() throws Exception {
    // env AT=addr,addr  B=before instrs, A=after
    int B = Integer.parseInt(System.getenv().getOrDefault("B","6")), A = Integer.parseInt(System.getenv().getOrDefault("A","6"));
    for (String s : System.getenv("AT").split(",")) {
      Address a = toAddr(s.trim()); println("DISASM @ "+a);
      Instruction i = getInstructionAt(a); if (i==null) i = getInstructionContaining(a);
      for (int k=0;k<B && i!=null;k++) i = i.getPrevious();
      for (int k=0;k<A+B && i!=null;k++) { println(String.format("  %s  %-40s %s", i.getAddress(), i.toString(), java.util.Arrays.toString(i.getBytes()).replaceAll("[\\[\\] ]",""))); i = i.getNext(); }
    }
  }
}
