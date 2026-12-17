// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.listing.*;
public class FindEI extends GhidraScript {
  public void run() throws Exception {
    String[] pats = {"_callOut","_evalJS","_addCallback","_initJS","flash.external","ExternalInterface"};
    for (String p : pats) {
      byte[] b = (p+"\0").getBytes();
      Address a = currentProgram.getMinAddress();
      int n=0;
      while (a!=null && n<10) {
        a = currentProgram.getMemory().findBytes(a, b, null, true, monitor);
        if (a==null) break;
        println("STR "+p+" @ "+a);
        ReferenceIterator it = currentProgram.getReferenceManager().getReferencesTo(a);
        while (it.hasNext()) { Reference r = it.next(); Function f = getFunctionContaining(r.getFromAddress());
          println("   xref from "+r.getFromAddress()+" fn="+(f==null?"?":f.getName()+"@"+f.getEntryPoint())); }
        a = a.add(1); n++;
      }
    }
  }
}
