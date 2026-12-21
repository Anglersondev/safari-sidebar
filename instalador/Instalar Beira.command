#!/bin/zsh
# Instalador da Beira. Dois cliques no Finder, ou: ./Instalar\ Beira.command [--sim]
#
# O que faz, nesta ordem:
#   1. Acha a Beira.app (ao lado deste arquivo, ou compila a partir do código).
#   2. Cria, só na primeira vez, a assinatura local "Beira local" (fica na pasta de dados da Beira).
#      Com ela o Mac reconhece a Beira como o mesmo app a cada atualização e não esquece as permissões.
#   3. Assina o app, fecha a Beira aberta e coloca a nova em Aplicativos.
#   4. Abre a Beira na tela de configuração, onde se liberam as permissões.
#
# Uso interno: --so-assinar <app> assina um app no lugar (usado pelo build.sh).
# Para testes: BEIRA_IDIOMA (ex.: ja), BEIRA_DESTINO, BEIRA_ASSINATURA e BEIRA_TESTE=1 (não fecha, não abre, não mexe nas permissões).
set -euo pipefail

AQUI="${0:A:h}"
ID="app.beira.sidebar"
NOME="Beira local"
DESTINO="${BEIRA_DESTINO:-/Applications}"
PASTA="${BEIRA_ASSINATURA:-$HOME/Library/Application Support/Beira/assinatura}"
CHAVEIRO="$PASTA/beira-assinatura.keychain-db"
SENHA="$PASTA/senha"
TESTE="${BEIRA_TESTE:-}"

diz()  { print -r -- "$@"; }
ok()   { print -r -- "  ✓ $@"; }
erro() { print -r -- ""; print -r -- "✗ $@" >&2; exit 1; }

# Textos no idioma do Mac (ou no escolhido na Beira). Vêm do próprio app; sem ele, em inglês.
TEXTOS=""
achar_textos() {
  local r="$1/Contents/Resources" l b
  local -a pref; pref=("$(defaults read "$ID" idioma 2>/dev/null || true)")
  [[ -n "${BEIRA_IDIOMA:-}" ]] && pref=("$BEIRA_IDIOMA")
  pref+=(${(f)"$(defaults read -g AppleLanguages 2>/dev/null | sed -n 's/^ *"\{0,1\}\([A-Za-z0-9-]*\)"\{0,1\},\{0,1\}$/\1/p')"})
  for l in $pref en; do
    [[ -n "$l" ]] || continue
    case "$l" in
      zh-Hans*|zh-CN*|zh-SG*|zh) l=zh-Hans ;;
      zh*) l=zh-Hant ;;
      no|no-*|nn*) l=nb ;;
      pt-PT|pt-AO|pt-MZ|pt-CV) l=pt-PT ;;
      pt*) l=pt-BR ;;
    esac
    for b in "$l" "${l%%-*}"; do
      [[ -f "$r/$b.lproj/Instalador.strings" ]] && { TEXTOS="$r/$b.lproj/Instalador.strings"; return 0; }
    done
  done
  return 0
}
# t <chave> <texto reserva> [valores de %1, %2…]
t() {
  local s="" n=1 v m
  [[ -n "$TEXTOS" ]] && s=$(plutil -extract "$1" raw -o - "$TEXTOS" 2>/dev/null) || s="$2"
  for v in "${@:3}"; do m="%$n"; s="${s/$m/$v}"; n=$((n+1)); done
  print -r -- "$s"
}

# Assinatura local: um certificado só deste Mac, num chaveiro próprio (não toca no chaveiro de login).
criar_assinatura() {
  [[ -f "$CHAVEIRO" && -f "$SENHA" ]] && return 0
  mkdir -p "$PASTA"; chmod 700 "$PASTA"
  local tmp; tmp=$(mktemp -d)
  local senha; senha=$(/usr/bin/openssl rand -hex 24)
  cat > "$tmp/c.cnf" <<'EOF'
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
CN = Beira local
[ ext ]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
  # O openssl do sistema gera um .p12 que o macOS aceita; o do Homebrew não.
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -keyout "$tmp/k.pem" -out "$tmp/c.pem" \
    -days 3650 -config "$tmp/c.cnf" >/dev/null 2>&1
  /usr/bin/openssl pkcs12 -export -inkey "$tmp/k.pem" -in "$tmp/c.pem" -name "$NOME" \
    -out "$tmp/b.p12" -passout pass:beira >/dev/null 2>&1
  rm -f "$CHAVEIRO"
  security create-keychain -p "$senha" "$CHAVEIRO"
  security set-keychain-settings "$CHAVEIRO"
  security unlock-keychain -p "$senha" "$CHAVEIRO"
  security import "$tmp/b.p12" -k "$CHAVEIRO" -P beira -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$senha" "$CHAVEIRO" >/dev/null 2>&1
  print -r -- "$senha" > "$SENHA"; chmod 600 "$SENHA"
  rm -rf "$tmp"
}

assinar() {
  local app="$1" ent; ent=$(mktemp)
  cat > "$ent" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.automation.apple-events</key>
  <true/>
</dict>
</plist>
EOF
  security unlock-keychain -p "$(<"$SENHA")" "$CHAVEIRO"
  codesign --force --sign "$NOME" --keychain "$CHAVEIRO" --options runtime --entitlements "$ent" "$app" 2>/dev/null
  rm -f "$ent"
  codesign --verify --strict "$app"
}

requisito() { codesign -dr - "$1" 2>&1 | sed -n 's/.*designated => //p'; }

if [[ "${1:-}" == "--so-assinar" ]]; then
  [[ -d "${2:-}" ]] || erro "Diga qual app assinar."
  criar_assinatura
  assinar "$2"
  exit 0
fi

# 1. Acha ou compila o app
ORIGEM=""
if [[ -d "$AQUI/Beira.app" ]]; then
  ORIGEM="$AQUI/Beira.app"
elif [[ -x "$AQUI/../build.sh" ]]; then
  command -v swift >/dev/null || erro "Command Line Tools: xcode-select --install"
  diz "Swift…"
  BEIRA_SEM_ASSINAR=1 "$AQUI/../build.sh" >/dev/null || erro "./build.sh"
  ORIGEM="${BEIRA_SAIDA:-$AQUI/../build}/Beira.app"
fi
[[ -d "$ORIGEM" ]] || erro "Beira.app ?"
achar_textos "$ORIGEM"
VERSAO=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ORIGEM/Contents/Info.plist" 2>/dev/null || echo "?")

diz ""
diz "$(t i01 "Beira Installer")"
diz "-------------------"

# 2. Requisitos e confirmação
VERSAO_MAC=$(sw_vers -productVersion)
[[ "${VERSAO_MAC%%.*}" -ge 14 ]] || erro "$(t i02 "Beira needs macOS 14 or later.") ($VERSAO_MAC)"

diz "$(t i03 "Beira %1 will be installed in %2." "$VERSAO" "$DESTINO")"
[[ -f "$CHAVEIRO" ]] || diz "$(t i04 "A local signature, only for this Mac, is also created.")"
if [[ "${1:-}" != "--sim" && -t 0 ]]; then
  diz ""
  print -rn -- "$(t i05 "Press Enter to continue, or close this window to cancel.") "
  read
fi
diz ""

# 3. Assinatura
criar_assinatura || erro "$(t i13 "The app could not be signed.")"
ok "$(t i06 "Local signature ready")"

PREPARO=$(mktemp -d)
ditto "$ORIGEM" "$PREPARO/Beira.app"
assinar "$PREPARO/Beira.app" || erro "$(t i13 "The app could not be signed.")"
ok "$(t i07 "App signed")"

# 4. Instala
[[ -w "$DESTINO" ]] || erro "$(t i14 "No permission to write to %1." "$DESTINO")"
if [[ -z "$TESTE" ]]; then
  osascript -e "tell application id \"$ID\" to quit" >/dev/null 2>&1 || true
  for i in {1..20}; do pgrep -x Beira >/dev/null || break; sleep 0.2; done
  pkill -x Beira 2>/dev/null || true
fi
ANTES=""
[[ -d "$DESTINO/Beira.app" ]] && ANTES=$(requisito "$DESTINO/Beira.app")
[[ -z "$ANTES" && -f "$PASTA/instalado" ]] && ANTES=$(<"$PASTA/instalado")
rm -rf "$DESTINO/Beira.app"
ditto "$PREPARO/Beira.app" "$DESTINO/Beira.app"
rm -rf "$PREPARO"
AGORA=$(requisito "$DESTINO/Beira.app")
print -r -- "$AGORA" > "$PASTA/instalado"
ok "$(t i08 "Beira installed in %1" "$DESTINO")"

# 5. Permissões antigas, presas a uma assinatura que não vale mais, só atrapalham: o Mac mostra
#    "ligado" e bloqueia. Apaga só as da Beira, e só quando a assinatura mudou.
if [[ "$ANTES" != "$AGORA" && -z "$TESTE" ]]; then
  tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
  tccutil reset AppleEvents "$ID" >/dev/null 2>&1 || true
  ok "$(t i09 "Old permissions were erased. The Mac will ask again.")"
else
  ok "$(t i10 "Permissions kept")"
fi

# 6. Abre na configuração
if [[ -z "$TESTE" ]]; then
  if [[ "$ANTES" != "$AGORA" ]]; then
    open "$DESTINO/Beira.app" --args --configurar
    diz ""
    diz "$(t i11 "Done. Beira is open and will ask for permissions, one at a time.")"
  else
    open "$DESTINO/Beira.app"
    diz ""
    diz "$(t i12 "Done. Beira was updated.")"
  fi
fi
diz ""
