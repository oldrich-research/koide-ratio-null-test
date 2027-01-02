"""Evaluate the written-out formulas of the lists with 60 digits (Python standard library only)."""
import ast
from decimal import Decimal as D, getcontext, localcontext

getcontext().prec = 60
PI = D("3.14159265358979323846264338327950288419716939937510582097494459")
NAMES = {
    "pi": PI,
    "e": D(1).exp(),
    "zeta2": PI * PI / 6,
    "gamma": D("0.577215664901532860606512090082402431042159335939923598805767235"),
    "catalan": D("0.915965594177219015054603514932384110774149374281672134266498120"),
    "mp_me": D("1836.15267343"),
    "mmu_me": D("206.7682827"),
    "mtau_me": D("3477.23"),
}
ALPHA = {"A": 1 / D("137.035999084"), "B": D("0.0072973525693")}
TINY = D("1e-40")


class Undefined(Exception):
    """The formula divides by an exact zero or takes the logarithm of zero."""


def _run(node, alpha):
    if isinstance(node, ast.Constant):
        return D(node.value)
    if isinstance(node, ast.Name):
        return alpha if node.id == "alpha" else NAMES[node.id]
    if isinstance(node, ast.UnaryOp) and isinstance(node.op, ast.USub):
        return -_run(node.operand, alpha)
    if isinstance(node, ast.Call):
        x = _run(node.args[0], alpha)
        if node.func.id == "exp":
            return x.exp()
        if node.func.id == "log":
            if x < TINY:
                raise Undefined
            return x.ln()
    if isinstance(node, ast.BinOp):
        a, b = _run(node.left, alpha), _run(node.right, alpha)
        if isinstance(node.op, ast.Add):
            return a + b
        if isinstance(node.op, ast.Sub):
            return a - b
        if isinstance(node.op, ast.Mult):
            return a * b
        if isinstance(node.op, ast.Div):
            if abs(b) < TINY:
                raise Undefined
            return a / b
        if isinstance(node.op, ast.Pow):
            if abs(a) < TINY and b < 0:
                raise Undefined
            return a ** int(b)
    raise ValueError(ast.dump(node))


def value(formula, which):
    """Value of a written-out formula of list `which` ('A' or 'B'), 60 digits."""
    return _run(ast.parse(formula.replace("^", "**"), mode="eval").body, ALPHA[which])
