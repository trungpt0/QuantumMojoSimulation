from circuit import QuantumCircuit
from transpiler import Target, CouplingMap, transpile
from dagcircuit import DAGCircuit

def main() raises:
    var cm1 = CouplingMap.ibm_q20_tokyo()
    var t1 = Target(4, cm1, ["CX", "RZ", "SX", "X"])
    var qc = QuantumCircuit(4)
    qc.RZ(0, 0.32)
    qc.RY(0, 0.75)
    qc.RZ(0, -0.41)

    qc.RZ(1, -0.58)
    qc.RY(1, 1.24)
    qc.RZ(1, 0.63)

    qc.RZ(2, 0.91)
    qc.RY(2, -0.82)
    qc.RZ(2, 1.37)

    qc.RZ(3, -1.12)
    qc.RY(3, 0.47)
    qc.RZ(3, 0.86)

    qc.CZ(0, 1)
    qc.CZ(1, 2)
    qc.CZ(2, 3)
    qc.CZ(3, 0)

    qc.RZ(0, 0.45)
    qc.RY(0, 1.23)
    qc.RZ(0, 0.87)

    qc.RZ(1, 1.56)
    qc.RY(1, 0.34)
    qc.RZ(1, 2.14)

    qc.RZ(2, 0.78)
    qc.RY(2, 1.92)
    qc.RZ(2, 0.56)

    qc.RZ(3, 1.35)
    qc.RY(3, 2.41)
    qc.RZ(3, 0.93)

    qc.RZ(0, -0.27)
    qc.RY(0, 0.84)
    qc.RZ(0, 1.15)

    qc.RZ(1, 0.62)
    qc.RY(1, -1.37)
    qc.RZ(1, 0.49)

    qc.RZ(2, -0.95)
    qc.RY(2, 0.73)
    qc.RZ(2, -0.38)

    qc.RZ(3, 1.42)
    qc.RY(3, -0.64)
    qc.RZ(3, 0.21)

    qc.CZ(0, 1)
    qc.CZ(1, 2)
    qc.CZ(2, 3)
    qc.CZ(3, 0)

    dag = transpile(qc, t1, cm1, verbose = True, qasm_path = "ghz.qasm", print_qasm = True)
    dag.print_dag()