// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class Scan extends GhidraScript {
  public void run() throws Exception {
    // env FN=addr  PAT=substring ; prints matching instrs and following 2
    Function f = getFunctionContaining(toAddr(System.getenv("FN")));
    InstructionIterator it = currentProgram.getListing().getInstructions(f.getBody(), true);
    while (it.hasNext()) { Instruction i = it.next();
      if (i.toString().contains(System.getenv("PAT"))) {
        println("MATCH "+i.getAddress()+" "+i);
        Instruction n = i; for (int k=0;k<3;k++){ n=n.getNext(); if(n==null)break; println("   "+n.getAddress()+" "+n+" "+java.util.Arrays.toString(n.getBytes()).replaceAll("[\\[\\] ]","")); }
      } }
  }
}
