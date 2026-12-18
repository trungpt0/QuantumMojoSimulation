from std.math import cos, sin
from gates import GateOp
from qmath import CMatrix
from transpiler import Target, BasisTranslator, KAKDecomposer, EulerDecomposer, QSDDecomposer

comptime MULTI_QUBIT_WEIGHT = 10
comptime DEFAULT_MAX_QUBITS = 10

def _cost(g: List[GateOp]) -> Int:
    var c = 0
    for i in range(len(g)):
        if len(g[i].qubit) >= 2:
            c += MULTI_QUBIT_WEIGHT
        else:
            c += 1
    return c

def _count_multi(g: List[GateOp]) -> Int:
    var c = 0
    for i in range(len(g)):
        if len(g[i].qubit) >= 2:
            c += 1
    return c

def _probe_matrix() -> CMatrix:
    var t = 0.7
    var p = 0.3
    var l = -1.1
    var c = cos(0.5 * t)
    var s = sin(0.5 * t)
    var m = CMatrix(2)
    m.set(0, 0, c, 0.0)
    m.set(0, 1, -cos(l) * s, -sin(l) * s)
    m.set(1, 0, cos(p) * s, sin(p) * s)
    m.set(1, 1, cos(p + l) * c, sin(p + l) * c)
    return m^

struct UnitarySynthesis(Copyable, Movable):
    var bt: BasisTranslator
    var kak: KAKDecomposer
    var qsd: QSDDecomposer
    var bases: List[String]
    var base_costs: List[Int]
    var names: List[String]
    var min_qubits: Int
    var max_qubits: Int
    var exhaustive_1q: Bool
    var n_1q: Int
    var n_2q: Int
    var n_nq: Int
    var n_skip: Int

    def __init__(
        out self,
        target: Target,
        min_qubits: Int = 1,
        max_qubits: Int = DEFAULT_MAX_QUBITS,
        exhaustive_1q: Bool = True,
        opt_a1: Bool = True,
        opt_a2: Bool = True,
    ) raises:
        self.bt = BasisTranslator(target)
        self.kak = KAKDecomposer()
        self.qsd = QSDDecomposer()
        self.bases = List[String]()
        self.base_costs = List[Int]()
        self.names = List[String]()
        self.names.append("UNITARY")
        self.min_qubits = min_qubits
        self.max_qubits = max_qubits
        self.exhaustive_1q = exhaustive_1q
        self.n_1q = 0
        self.n_2q = 0
        self.n_nq = 0
        self.n_skip = 0
        self._probe_bases()

    def _probe_bases(mut self) raises:
        var cand = List[String]()
        cand.append("ZSX")
        cand.append("U")
        cand.append("ZYZ")
        cand.append("ZXZ")
        var test = _probe_matrix()
        for i in range(len(cand)):
            try:
                var dec = EulerDecomposer(cand[i])
                var g = self.bt.translate(dec.gates(test, 0))
                var c = _cost(g)
                var pos = len(self.bases)
                while pos > 0 and self.base_costs[pos - 1] > c:
                    pos -= 1
                self.bases.insert(pos, cand[i])
                self.base_costs.insert(pos, c)
            except err:
                pass
        if len(self.bases) == 0:
            raise Error("UnitarySynthesis: target could not be translated using any Euler basis (ZSX/U/ZYZ/ZXZ)")

    def best_basis(self) -> String:
        return self.bases[0]

    def add_name(mut self, name: String) raises:
        self.names.append(name)

    def _is_unitary_op(self, name: String) -> Bool:
        for i in range(len(self.names)):
            if self.names[i] == name:
                return True
        return False

    def _synth_1q(self, u: CMatrix, q: Int) raises -> List[GateOp]:
        var best = self.bt.translate(EulerDecomposer(self.bases[0]).gates(u, q))
        if not self.exhaustive_1q:
            return best^
        var bc = _cost(best)
        for i in range(1, len(self.bases)):
            try:
                var g = self.bt.translate(EulerDecomposer(self.bases[i]).gates(u, q))
                var c = _cost(g)
                if c < bc:
                    bc = c
                    best = g^
            except err:
                pass
        return best^

    def _synth_2q(mut self, u: CMatrix, q0: Int, q1: Int) raises -> List[GateOp]:
        return self.bt.translate(self.kak.decompose(u, q0, q1, self.bases[0]))

    def _synth_nq(mut self, u: CMatrix, qubits: List[Int]) raises -> List[GateOp]:
        return self.bt.translate(self.qsd.gates(u, qubits))

    def synthesize(mut self, u: CMatrix, qubits: List[Int]) raises -> List[GateOp]:
        var k = len(qubits)
        if k == 0:
            raise Error("UnitarySynthesis: no qubits specified")
        if (1 << k) != u.n:
            raise Error("UnitarySynthesis: unitary matrix size does not match number of qubits")
        if k > self.max_qubits:
            raise Error("UnitarySynthesis: number of qubits exceeds maximum allowed")
        if not u.is_unitary():
            raise Error("UnitarySynthesis: matrix is not unitary")
        if k == 1:
            self.n_1q += 1
            return self._synth_1q(u, qubits[0])
        if k == 2:
            self.n_2q += 1
            return self._synth_2q(u, qubits[0], qubits[1])
        self.n_nq += 1
        return self._synth_nq(u, qubits)

    def synthesize_flat(mut self, flat: List[Float64], qubits: List[Int]) raises -> List[GateOp]:
        var dim = 1 << len(qubits)
        if len(flat) != 2 * dim * dim:
            raise Error("UnitarySynthesis: flat array size " + String(len(flat)) + " does not match number of qubits, needed " + String(2 * dim * dim))
        return self.synthesize(CMatrix.from_flat(flat, dim), qubits)

    def run(mut self, gates: List[GateOp]) raises -> List[GateOp]:
        self.n_1q = 0
        self.n_2q = 0
        self.n_nq = 0
        self.n_skip = 0
        var res = List[GateOp]()
        for i in range(len(gates)):
            if not self._is_unitary_op(gates[i].name):
                res.append(gates[i].copy())
                continue
            if len(gates[i].qubit) < self.min_qubits:
                self.n_skip += 1
                res.append(gates[i].copy())
                continue
            var qs = gates[i].qubit.copy()
            var sub = self.synthesize_flat(gates[i].theta, qs)
            for k in range(len(sub)):
                res.append(sub[k].copy())
        return res^
    
    def stats(self) -> String:
        return ("UnitarySynthesis: 1q=" + String(self.n_1q) + ", 2q=" + String(self.n_2q) + ", nq=" + String(self.n_nq) + ", skip=" + String(self.n_skip) + ", basic=" + self.bases[0])

def unitary_synthesis(gates: List[GateOp], target: Target, min_qubits: Int = 1) raises -> List[GateOp]:
    var p = UnitarySynthesis(target, min_qubits)
    return p.run(gates)

def synthesize_unitary(u: CMatrix, qubits: List[Int], target: Target) raises -> List[GateOp]:
    var p = UnitarySynthesis(target)
    return p.synthesize(u, qubits)

def multi_qubit_count(g: List[GateOp]) -> Int:
    return _count_multi(g)