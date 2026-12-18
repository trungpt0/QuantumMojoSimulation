from gates import GateOp
from dagcircuit import DAGCircuit
from transpiler import (
    Target, UnitarySynthesis, ccz_definition, toffoli_standard,
    mcx_vchain, mcx_recursion, mcx_gray_code, mcmt_synthesize,
    mcphase_synthesize, mcrz_synthesize, mcry_synthesize, mcrx_synthesize, mcu_synthesize,
)

comptime MAX_ROUNDS = 100000

def _head(q: List[Int], n: Int) -> List[Int]:
    var r = List[Int]()
    for i in range(n):
        r.append(q[i])
    return r^

struct HighLevelSynthesis(Copyable, Movable):
    var target: Target
    var us: UnitarySynthesis
    var n_mcx: Int
    var n_ccx: Int
    var n_ccz: Int
    var n_mcu: Int
    var n_unitary: Int

    def __init__(out self, target: Target) raises:
        self.target = target.copy()
        self.us = UnitarySynthesis(target)
        self.n_mcx = 0
        self.n_ccx = 0
        self.n_ccz = 0
        self.n_mcu = 0
        self.n_unitary = 0

    @staticmethod
    def _is_mcx(name: String) -> Bool:
        return name == "MCX" or name == "C3X" or name == "C4X"

    @staticmethod
    def _is_mcu(name: String) -> Bool:
        return (name == "MCP" or name == "MCPHASE" or name == "MCRZ" 
                or name == "MCRY" or name == "MCRX" or name == "MCU" 
                or name == "MCU1" or name == "MCU3" or name == "MCMT")
    
    def _needs(self, g: GateOp) -> Bool:
        if g.name == "UNITARY" or self._is_mcx(g.name) or self._is_mcu(g.name):
            return not self.target.supports_gate(g.name)
        if g.name == "CCX":
            return not self.target.has_ccx()
        if g.name == "CCZ":
            return not self.target.has_ccz()
        return False

    def _idle_qubits(self, dag: DAGCircuit) -> List[Int]:
        var used = List[Bool]()
        for _ in range(dag.qubits):
            used.append(False)
        for i in range(len(dag.nodes)):
            if dag.nodes[i].type != "gate":
                continue
            for k in range(len(dag.nodes[i].gate.qubit)):
                used[dag.nodes[i].gate.qubit[k]] = True
        var idle = List[Int]()
        for q in range(dag.qubits):
            if not used[q]:
                idle.append(q)
        return idle^

    def _synth_mcx(mut self, g: GateOp, idle: List[Int]) -> List[GateOp]:
        var k = len(g.qubit)
        var controls = _head(g.qubit, k - 1)
        var target = g.qubit[k - 1]
        var nc = k - 1
        self.n_mcx += 1
        if nc >= 3 and len(idle) >= nc - 2:
            return mcx_vchain(controls, target, _head(idle, nc - 2))
        if nc >= 3 and len(idle) >= 1:
            return mcx_recursion(controls, target, idle[0])
        return mcx_gray_code(controls, target)
    
    def _synth_mcu(mut self, g: GateOp) raises -> List[GateOp]:
        self.n_mcu += 1
        var k = len(g.qubit)
        var name = g.name
        if name == "MCMT":
            var nt = Int(g.theta[0])
            var targets = List[Int]()
            for i in range(k - nt, k):
                targets.append(g.qubit[i])
            var params = List[Float64]()
            for i in range(1, len(g.theta)):
                params.append(g.theta[i])
            return mcmt_synthesize(_head(g.qubit, k - nt), targets, self.target, "X", params)
        var controls = _head(g.qubit, k - 1)
        var t = g.qubit[k - 1]
        if name == "MCP" or name == "MCPHASE":
            return mcphase_synthesize(controls, t, self.target, g.theta[0])
        if name == "MCRZ":
            return mcrz_synthesize(controls, t, self.target, g.theta[0])
        if name == "MCRY":
            return mcry_synthesize(controls, t, self.target, g.theta[0])
        if name == "MCRX":
            return mcrx_synthesize(controls, t, self.target, g.theta[0])
        return mcu_synthesize(controls, t, self.target, g.theta[0], g.theta[1], g.theta[2])

    def _synth(mut self, g: GateOp, idle: List[Int]) raises -> List[GateOp]:
        if g.name == "UNITARY":
            self.n_unitary += 1
            return self.us.synthesize_flat(g.theta, g.qubit)
        if self._is_mcx(g.name):
            return self._synth_mcx(g, idle)
        if self._is_mcu(g.name):
            return self._synth_mcu(g)
        if g.name == "CCX":
            self.n_ccx += 1
            return toffoli_standard(g.qubit[0], g.qubit[1], g.qubit[2])
        self.n_ccz += 1
        return ccz_definition(g.qubit[0], g.qubit[1], g.qubit[2])

    def run(mut self, dag: DAGCircuit) raises -> DAGCircuit:
        var d = dag.copy()
        var idle = self._idle_qubits(d)
        for _ in range(MAX_ROUNDS):
            var order = d.topological_sort()
            var found = -1
            for i in range(len(order)):
                var nid = order[i]
                if d.nodes[nid].type == "gate" and self._needs(d.nodes[nid].gate):
                    found = nid
                    break
            if found < 0:
                return d^
            var sub = self._synth(d.nodes[found].gate, idle)
            var block = List[Int]()
            block.append(found)
            d.replace_block_operations(sub, block)
        raise Error("HighLevelSynthesis: exceeded maximum number of rounds")
    
    def stats(self) -> String:
        return ("HighLevelSynthesis: mcx=" + String(self.n_mcx) +
                ", ccx=" + String(self.n_ccx) +
                ", ccz=" + String(self.n_ccz) +
                ", mcu=" + String(self.n_mcu) +
                ", unitary=" + String(self.n_unitary))