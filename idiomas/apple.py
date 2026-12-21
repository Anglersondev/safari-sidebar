#!/usr/bin/env python3
"""Lê do próprio macOS como o Safari e os Ajustes chamam cada item em cada idioma e grava apple.json."""
import json, os, plistlib
A = os.path.dirname(os.path.abspath(__file__))
S = "/System/Cryptexes/OS/System/Library/PrivateFrameworks/Safari.framework/Versions/A/Resources"
N = "/Applications/Safari.app/Contents/Resources"
P = "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable"
T = "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/Resources/Localizable.loctable"
W = "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/universalAccessAuthWarn.app/Contents/Resources/"
MAPA = {"zh-Hans": "zh_CN", "zh-Hant": "zh_TW", "nb": "no", "pt-BR": "pt", "pt-PT": "pt_PT"}
def ler(p):
    try: return plistlib.load(open(p, "rb"))
    except Exception: return {}
priv = plistlib.load(open(P, "rb")); r = {}
tcc, avi, seg = (plistlib.load(open(x, "rb")) for x in (T, W + "Localizable.loctable", W + "SecurityWarning.loctable"))
def tab(t, c, d):
    """O idioma na tabela: as da Apple usam pt ou pt_BR, en ou en_GB, conforme o arquivo."""
    return t.get({"pt-BR": "pt_BR"}.get(c, d)) or t.get(d) or t.get("en_GB" if c == "en" else "") or {}
for f in sorted(os.listdir(A)):
    if not f.endswith(".txt"): continue
    c = f[:-4]; d = MAPA.get(c, c); L = f"{S}/{d}.lproj"; X = f"{N}/{'en_GB' if c == 'en' else d}.lproj"
    dev, adv, loc = ler(X + "/DeveloperPreferences.strings"), ler(X + "/AdvancedPreferences.strings"), ler(L + "/Localizable.strings")
    pr = priv.get("pt_BR" if c == "pt-BR" else d, {})
    r[c] = {"eventos": dev.get("239.title"), "recursos": adv.get("LD3-87-EgS.title"), "avancado": loc.get("Advanced"),
            "desenvolvedor": loc.get("Developer"), "automacao": pr.get("AUTOMATION"), "acessibilidade": pr.get("ACCESSIBILITY_APPS"),
            # A mesma permissão mudou de nome: até o macOS 26, do 27.0 ao 27.2 e do 27.3 em diante.
            "dispositivo": tab(avi, c, d).get("window.title.accessibility"), "protecao": pr.get("ACCESSIBILITY"),
            "sempre": pr.get("ACCESSIBILITY_DESTINATION_ALLOWED"), "perguntar": pr.get("ACCESSIBILITY_DESTINATION_ASK"), "escolherApps": pr.get("ACCESSIBILITY_ADD_CHOOSE_APPS"),
            "acessoDisco": pr.get("ALL_FILES"), "escolherPastas": pr.get("FDA_ASK_CHOOSE_FOLDERS"),
            "permitir": tab(tcc, c, d).get("REQUEST_ACCESS_ALLOW"), "abrirAjustes": tab(seg, c, d).get("933.title")}
    # Alguns textos vêm com variação por aparelho: vale a do Mac.
    r[c] = {k: v["NSStringDeviceSpecificRuleType"]["mac"] if isinstance(v, dict) else v for k, v in r[c].items()}
    r[c] = {k: v and v[0].upper() + v[1:] for k, v in r[c].items()}  # o ucraniano vem com inicial minúscula
    falta = [k for k, v in r[c].items() if not v]
    if falta: print(c, "sem", falta)
json.dump(r, open(A + "/apple.json", "w"), ensure_ascii=False, indent=1, sort_keys=True)
print(len(r), "idiomas; pt-BR:", r["pt-BR"])
