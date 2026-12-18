from gates import GateOp
from circuit import QuantumCircuit
from dagcircuit import DAGCircuit

def _name2(name: String) -> String:
    if name == "U" or name == "U3":
        return "u3"
    if name == "P" or name == "U1" or name == "PHASE":
        return "u1"
    if name == "CNOT":
        return "cx"
    if name == "CP" or name == "CPHASE":
        return "cu1"
    if name == "I":
        return "id"
    return name.lower()

def _name3(name: String) -> String:
    if name == "U" or name == "U3":
        return "U"
    if name == "P" or name == "U1" or name == "PHASE":
        return "p"
    if name == "CNOT":
        return "cx"
    if name == "CPHASE" or name == "CU1":
        return "cp"
    if name == "I":
        return "id"
    return name.lower()

def _defs3(used: List[String]) -> String:
    var has_sxdg = False
    var has_ecr = False
    var has_rccx = False
    for i in range(len(used)):
        if used[i] == "SXDG":
            has_sxdg = True
        elif used[i] == "ECR":
            has_ecr = True
        elif used[i] == "RCCX":
            has_rccx = True
    var s = String("")
    if has_sxdg:
        s += "gate sxdg a { h a; sdg a; h a; }\n"
    if has_ecr:
        s += "gate rzx(theta) a, b { h b; cx a, b; rz(theta) b; cx a, b; h b; }\n"
        s += "gate ecr a, b { rzx(pi/4) a, b; x a; rzx(-pi/4) a, b; }\n"
    if has_rccx:
        s += "gate rccx a, b, c { h c; t c; cx b, c; tdg c; cx a, c; t c; cx b, c; tdg c; h c; }\n"
    return s^

def _qref(q: Int) -> String:
    return "q[" + String(q) + "]"

def _qlist(g: GateOp) -> String:
    var s = String("")
    for i in range(len(g.qubit)):
        if i > 0:
            s += ", "
        s += _qref(g.qubit[i])
    return s^

def _params(g: GateOp) -> String:
    if len(g.theta) == 0:
        return ""
    var s = String("(")
    for k in range(len(g.theta)):
        if k > 0:
            s += ", "
        s += String(g.theta[k])
    return s + ")"

def _line(g: GateOp, version: Int) -> String:
    var name = g.name.upper()
    if name == "MEASURE":
        var q = g.qubit[0]
        if version >= 3:
            return "c[" + String(q) + "] = measure " + _qref(q) + ";"
        return "measure " + _qref(q) + " -> c[" + String(q) + "];"
    if name == "BARRIER":
        return "barrier " + _qlist(g) + ";"
    if name == "RESET":
        return "reset " + _qlist(g) + ";"
    var nm = _name3(name) if version >= 3 else _name2(name)
    return nm + _params(g) + " " + _qlist(g) + ";"

def gates_to_qasm(gates: List[GateOp], n: Int, version: Int = 3) -> String:
    var has_measure = False
    var used = List[String]()
    for i in range(len(gates)):
        var nm = gates[i].name.upper()
        if nm == "MEASURE":
            has_measure = True
        var seen = False
        for k in range(len(used)):
            if used[k] == nm:
                seen = True
                break
        if not seen:
            used.append(nm)
    var s = String("")
    if version >= 3:
        s += "OPENQASM 3.0;\ninclude \"stdgates.inc\";\n"
        s += _defs3(used)
        s += "qubit[" + String(n) +"] q;\n"
        if has_measure:
            s += "bit[" + String(n) +"] c;\n"
    else:
        s += "OPENQASM 2.0;\ninclude \"qelib1.inc\";\n"
        s += "qreg q[" + String(n) +"];\n"
        if has_measure:
            s += "creg c[" + String(n) +"];\n"
    for i in range(len(gates)):
        s += _line(gates[i], version) + "\n"
    return s^

def dag_gates(dag: DAGCircuit) -> List[GateOp]:
    var g = List[GateOp]()
    var order = dag.topological_sort()
    for i in range(len(order)):
        if dag.nodes[order[i]].type == "gate":
            g.append(dag.nodes[order[i]].gate.copy())
    return g^

def dag_to_qasm(dag: DAGCircuit, version: Int = 3) -> String:
    return gates_to_qasm(dag_gates(dag), dag.qubits, version)

def circuit_to_qasm(qc: QuantumCircuit, version: Int = 3) -> String:
    return gates_to_qasm(qc.gates, qc.n, version)

def save_qasm(dag: DAGCircuit, path: String, version: Int = 3) raises:
    with open(path, "w") as f:
        f.write(dag_to_qasm(dag, version))

def save_circuit_qasm(qc: QuantumCircuit, path: String, version: Int = 3) raises:
    with open(path, "w") as f:
        f.write(circuit_to_qasm(qc, version))