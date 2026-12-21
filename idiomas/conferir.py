#!/usr/bin/env python3
"""Confere se cada idioma tem os mesmos grupos, linhas e marcadores do pt-BR."""
import glob, os, re, sys
A = os.path.dirname(os.path.abspath(__file__))
def grupos(p): return [g.split("\n") for g in open(p, encoding="utf-8").read().strip("\n").split("\n\n")]
def marcas(s): return sorted(re.findall(r"%\d|\{\w+\}", s))
base = grupos(A + "/pt-BR.txt"); erros = 0
alvo = sys.argv[1:] or sorted(os.path.basename(f)[:-4] for f in glob.glob(A + "/*.txt"))
for l in alvo:
    g = grupos(f"{A}/{l}.txt")
    if len(g) != len(base): print(l, "grupos", len(g), "esperado", len(base)); erros += 1
    for i, (a, b) in enumerate(zip(base, g)):
        if len(a) != len(b): print(l, "grupo", i + 1, "linhas", len(b), "esperado", len(a)); erros += 1; continue
        for x, y in zip(a, b):
            mx, my = marcas(x), marcas(y)
            if mx != my or not y.strip(): print(l, "|", x, "|", y); erros += 1
chaves = [k for g in base for k in g]
rep = {k for k in chaves if chaves.count(k) > 1}
if rep: print("chaves repetidas:", rep); erros += 1
print(len(alvo), "idiomas,", len(chaves), "textos,", erros, "erros"); sys.exit(bool(erros))
