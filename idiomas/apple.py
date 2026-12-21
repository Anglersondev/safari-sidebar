#!/usr/bin/env python3
"""Lê do próprio macOS como o Safari e os Ajustes chamam cada item em cada idioma e grava apple.json."""
import json, os, plistlib
A = os.path.dirname(os.path.abspath(__file__))
S = "/System/Cryptexes/OS/System/Library/PrivateFrameworks/Safari.framework/Versions/A/Resources"
N = "/Applications/Safari.app/Contents/Resources"
P = "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable"
MAPA = {"zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "nb": "no", "pt-BR": "pt", "pt-PT": "pt_PT"}
def ler(p):
    try: return plistlib.load(open(p, "rb"))
    except Exception: return {}
priv = plistlib.load(open(P, "rb")); r = {}
for f in sorted(os.listdir(A)):
    if not f.endswith(".txt"): continue
    c = f[:-4]; d = MAPA.get(c, c); L = f"{S}/{d}.lproj"; X = f"{N}/{'en_GB' if c == 'en' else d}.lproj"
    dev, adv, loc = ler(X + "/DeveloperPreferences.strings"), ler(X + "/AdvancedPreferences.strings"), ler(L + "/Localizable.strings")
    pr = priv.get("pt_BR" if c == "pt-BR" else d, {})
    r[c] = {"eventos": dev.get("239.title"), "recursos": adv.get("LD3-87-EgS.title"), "avancado": loc.get("Advanced"),
            "desenvolvedor": loc.get("Developer"), "automacao": pr.get("AUTOMATION"), "acessibilidade": pr.get("ACCESSIBILITY_APPS")}
    r[c] = {k: v and v[0].upper() + v[1:] for k, v in r[c].items()}  # o ucraniano vem com inicial minúscula
    falta = [k for k, v in r[c].items() if not v]
    if falta: print(c, "sem", falta)
json.dump(r, open(A + "/apple.json", "w"), ensure_ascii=False, indent=1, sort_keys=True)
print(len(r), "idiomas; pt-BR:", r["pt-BR"])
