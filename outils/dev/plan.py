"""Fabrique PLAN_DU_CODE.md : chaque script, à quoi il sert, et ses fonctions avec leur numéro de ligne. À lancer depuis n'importe où."""
import os, re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", "projet"))
out = ["# Plan du code (fabriqué automatiquement par outils/dev/plan.py)", ""]
files = []
for base, _, names in os.walk(os.path.join(ROOT, "scripts")):
    files += [os.path.join(base, n) for n in names if n.endswith(".gd")]
for path in sorted(files, key=lambda p: (os.path.dirname(p), p)):
    lines = open(path, encoding="utf-8").read().split("\n")
    out += ["", "## %s (%d lignes)" % (os.path.relpath(path, ROOT), len(lines))]
    head = [l[2:].strip() for l in lines[:12] if l.startswith("##")]
    if head:
        out.append(" ".join(head))
    doc = ""
    for i, l in enumerate(lines, 1):
        if l.startswith("##"):
            doc = (doc + " " + l[2:].strip()).strip()
        elif re.match(r"(static )?func ", l):
            out.append("- %d `%s`%s" % (i, l.rstrip(":").strip(), " : " + doc if doc else ""))
            doc = ""
        elif l.strip():
            doc = ""
open(os.path.join(HERE, "PLAN_DU_CODE.md"), "w", encoding="utf-8").write("\n".join(out) + "\n")
print(len(files), "scripts,", len(out), "lignes")
