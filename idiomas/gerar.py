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
    if len(g[-1]) != 2 or any("{app}" not in linha for linha in g[-1]):
        sys.exit(f"{c}: confira as mensagens de permissão no último grupo")
    L = f"{destino}/{c}.lproj"; os.makedirs(L, exist_ok=True)
    t = {k: v for a, b in zip(base[:-1], g[:-1]) for k, v in zip(a, b)}
    gravar(L + "/Localizable.strings", t)
    # Nomes do Safari e dos Ajustes: o app usa os do idioma do Mac, que é o que aparece na tela da pessoa.
    gravar(L + "/Apple.strings", nomes)
    gravar(L + "/InfoPlist.strings", {"NSAppleEventsUsageDescription": g[-1][0].replace("{app}", app),
                                      "NSFileProviderDomainUsageDescription": g[-1][1].replace("{app}", app)})
