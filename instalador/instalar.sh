#!/bin/zsh
# Assina e instala o app. Quem chama é o próprio app (Instalador.swift) e o build.sh:
#   instalar.sh --so-assinar <app>                  assina um app no lugar
#   instalar.sh <app de origem> <pasta de destino>  assina uma cópia e instala
#
# Cria, só na primeira vez, a assinatura local "Safari Sidebar local" (fica na pasta de dados do app).
# Com ela o Mac reconhece o app como o mesmo app a cada atualização e não esquece as permissões.
# Cada etapa imprime uma linha #etapa; o app mostra o texto dela no idioma da pessoa.
# Sai com 2 se não conseguiu assinar e 3 se não pôde gravar no destino.
# Para testes: BEIRA_ASSINATURA e BEIRA_TESTE=1 (não mexe nas permissões).
set -euo pipefail

ID="app.beira.sidebar"
NOME="Safari Sidebar local"
APP="Safari Sidebar.app"
PASTA="${BEIRA_ASSINATURA:-$HOME/Library/Application Support/Safari Sidebar/assinatura}"
CHAVEIRO="$PASTA/safari-sidebar.keychain-db"
SENHA="$PASTA/senha"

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
CN = Safari Sidebar local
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
  criar_assinatura
  assinar "$2"
  exit 0
fi

ORIGEM="$1"; DESTINO="$2"
criar_assinatura || exit 2
print "#assinatura"

PREPARO=$(mktemp -d)
trap 'rm -rf "$PREPARO"' EXIT
ditto "$ORIGEM" "$PREPARO/$APP"
assinar "$PREPARO/$APP" || exit 2
print "#assinado"

mkdir -p "$DESTINO" 2>/dev/null || exit 3
[[ -w "$DESTINO" ]] || exit 3
ANTES=""
[[ -d "$DESTINO/$APP" ]] && ANTES=$(requisito "$DESTINO/$APP")
[[ -z "$ANTES" && -f "$PASTA/instalado" ]] && ANTES=$(<"$PASTA/instalado")
# A cópia assinada precisa estar completa e verificada no volume de destino antes da troca.
TROCA=$(mktemp -d "$DESTINO/.safari-sidebar.XXXXXX") || exit 3
trap 'rm -rf "$PREPARO" "$TROCA/novo.app"; rmdir "$TROCA" 2>/dev/null || true' EXIT
ditto "$PREPARO/$APP" "$TROCA/novo.app" || exit 3
codesign --verify --strict "$TROCA/novo.app" || exit 2
AGORA=$(requisito "$TROCA/novo.app")
if [[ -e "$DESTINO/$APP" ]]; then
  [[ ! -L "$DESTINO/$APP" && "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$DESTINO/$APP/Contents/Info.plist")" == "$ID" ]] || exit 3
  mv "$DESTINO/$APP" "$TROCA/anterior.app" || exit 3
fi
if ! mv "$TROCA/novo.app" "$DESTINO/$APP"; then
  [[ ! -d "$TROCA/anterior.app" ]] || mv "$TROCA/anterior.app" "$DESTINO/$APP"
  exit 3
fi
rm -rf "$TROCA/anterior.app"
print -r -- "$AGORA" > "$PASTA/instalado"
print "#instalado"

# Permissões antigas, presas a uma assinatura que não vale mais, só atrapalham: o Mac mostra
# "ligado" e bloqueia. Apaga só as deste app, e só quando a assinatura mudou.
if [[ "$ANTES" != "$AGORA" ]]; then
  if [[ -z "${BEIRA_TESTE:-}" ]]; then
    tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
    tccutil reset AppleEvents "$ID" >/dev/null 2>&1 || true
  fi
  print "#configurar"
fi
