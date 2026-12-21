#!/usr/bin/env python3
"""Gera <idioma>.lproj a partir de idiomas/*.txt. Uso: gerar.py <pasta Resources do app>"""
import glob, json, os, plistlib, sys
A = os.path.dirname(os.path.abspath(__file__)); destino = sys.argv[1]
def grupos(p): return [g.split("\n") for g in open(p, encoding="utf-8").read().strip("\n").split("\n\n")]
base = grupos(A + "/pt-BR.txt"); apple = json.load(open(A + "/apple.json"))
app = plistlib.load(open(A + "/../Resources/Info.plist", "rb"))["CFBundleDisplayName"]
def gravar(p, d):
    with open(p, "wb") as f: plistlib.dump(d, f, fmt=plistlib.FMT_BINARY)
for arq in sorted(glob.glob(A + "/*.txt")):
    c = os.path.basename(arq)[:-4]; g = grupos(arq); nomes = apple[c]
    def tr(s):
        for k, v in nomes.items(): s = s.replace("{%s}" % k, v)
        return s
    L = f"{destino}/{c}.lproj"; os.makedirs(L, exist_ok=True)
    t = {k: tr(v) for a, b in zip(base[:-1], g[:-1]) for k, v in zip(a, b)}
    t.update({"{%s}" % k: v for k, v in nomes.items()})
    gravar(L + "/Localizable.strings", t)
    ult = [s.replace("{app}", app) for s in g[-1]]
    gravar(L + "/InfoPlist.strings", {"NSAppleEventsUsageDescription": ult[0]})
    gravar(L + "/Instalador.strings", {f"i{n:02}": s for n, s in enumerate(ult[1:], 1)})
