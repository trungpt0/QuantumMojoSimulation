from circuit import QuantumCircuit
from dagcircuit import DAGCircuit
from qasm import dag_to_qasm
from transpiler import (
    Target, CouplingMap, BasisTranslator, HighLevelSynthesis, UnitarySynthesis, Gate1Q,
    VF2Layout, SabreLayout, SabreSwap, ConsolidateBlocks,
    InverseCancellation, CommutativeInverseCancellation,
    RemoveIdentityEquivalent, RemoveDiagonalGatesBeforeMeasure,
)

comptime MAX_1Q_ROUNDS = 1000000

def count_2q(dag: DAGCircuit) -> Int:
    var c = 0
    for i in range(len(dag.nodes)):
        if dag.nodes[i].type == "gate" and len(dag.nodes[i].gate.qubit) >= 2:
            c += 1
    return c

def _better(a: DAGCircuit, b: DAGCircuit) -> Bool:
    var a2 = count_2q(a)
    var b2 = count_2q(b)
    if a2 != b2:
        return a2 < b2
    return a.count_operation() < b.count_operation()

def _log(verbose: Bool, stage: String, dag: DAGCircuit):
    if verbose:
        print("[" + stage + "] gates =", dag.count_operation(), "| 2q =", count_2q(dag), "| depth =", dag.depth())

def _list_str(xs: List[Int]) -> String:
    var s = String("[")
    for i in range(len(xs)):
        if i > 0:
            s += ", "
        s += String(xs[i])
    return s + "]"

def _layout_match(dag: DAGCircuit, cm: CouplingMap) -> Bool:
    if len(dag.layout) < dag.qubits:
        return False
    for i in range(len(dag.nodes)):
        if dag.nodes[i].type != "gate" or len(dag.nodes[i].gate.qubit) != 2:
            continue
        var a = dag.layout[dag.nodes[i].gate.qubit[0]]
        var b = dag.layout[dag.nodes[i].gate.qubit[1]]
        if a < 0 or b < 0 or not (cm.connected(a, b) or cm.connected(b, a)):
            return False
    return True

def _local_opt(dag: DAGCircuit, target: Target) raises -> DAGCircuit:
    var d = RemoveDiagonalGatesBeforeMeasure().run(dag)
    d = RemoveIdentityEquivalent().run(d)
    d = InverseCancellation().run(d)
    d = CommutativeInverseCancellation().run(d)
    return d^

def resynth_2q(
    dag: DAGCircuit, 
    mut hls: HighLevelSynthesis, 
    bt: BasisTranslator,
    target: Target
) -> DAGCircuit:
    try:
        var c = ConsolidateBlocks().run(dag)
        c = hls.run(c)
        c = bt.run(c)
        if _better(c, dag):
            return c^
    except e:
        pass
    return dag.copy()

def write_qasm(dag: DAGCircuit, path: String) raises:
    var s = dag_to_qasm(dag)
    s += "// layout (logic -> physical): " + _list_str(dag.layout) + "\n"
    with open(path, "w") as f:
        f.write(s)

def transpile_dag(
    dag_in: DAGCircuit,
    target: Target,
    cm: CouplingMap,
    optimization_level: Int = 0,
    layout_trials: Int = 20,
    max_iter: Int = 10,
    verbose: Bool = False,
    qasm_path: String = "",
    print_qasm: Bool = False
) raises -> DAGCircuit:
    var hls = HighLevelSynthesis(target)
    var bt = BasisTranslator(target)
    var dag = dag_in.copy()
    _log(verbose, "input", dag)
    # Stage 1: Init
    dag = hls.run(dag)
    dag = RemoveIdentityEquivalent().run(dag)
    dag = InverseCancellation().run(dag)
    dag = CommutativeInverseCancellation().run(dag)
    _log(verbose, "init", dag)
    # Stage 2: Layout
    var vf2 = VF2Layout().run(dag, cm)
    if _layout_match(vf2, cm):
        dag = vf2^
        if verbose:
            print("[layout]: VF2 Layout")
    else:
        dag = SabreLayout(trials = layout_trials).run(dag, cm)
        if verbose:
            print("[layout]: Sabre Layout")
    _log(verbose, "layout", dag)
    # Stage 3: Routing
    var router = SabreSwap()
    dag = router.run(dag, cm)
    _log(verbose, "routing", dag)
    # Stage 4: Translation
    dag = hls.run(dag)
    dag = bt.run(dag)
    _log(verbose, "translation", dag)
    # Stage 5: Optimization
    for it in range(max_iter):
        var cand = _local_opt(dag, target)
        cand = resynth_2q(cand, hls, bt, target)
        if not _better(cand, dag):
            break
        dag = cand^
        _log(verbose, "optimization #" + String(it + 1), dag)
    if verbose:
        print(hls.stats())
        print("layout =", _list_str(dag.layout))
    if len(qasm_path) > 0:
        write_qasm(dag, qasm_path)
        if verbose:
            print("[qasm]:", qasm_path)
    if print_qasm:
        print(dag_to_qasm(dag))
    return dag^

def transpile(
    qc: QuantumCircuit,
    target: Target,
    cm: CouplingMap,
    optimization_level: Int = 0,
    layout_trials: Int = 20,
    max_iter: Int = 10,
    verbose: Bool = False,
    qasm_path: String = "",
    print_qasm: Bool = False
) raises -> DAGCircuit:
    return transpile_dag(
        DAGCircuit.from_circuit(qc),
        target,
        cm,
        optimization_level,
        layout_trials,
        max_iter,
        verbose,
        qasm_path,
        print_qasm
    )