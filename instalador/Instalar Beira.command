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
# Para testes: BEIRA_DESTINO, BEIRA_ASSINATURA e BEIRA_TESTE=1 (não fecha, não abre, não mexe nas permissões).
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

diz ""
diz "Instalador da Beira"
diz "-------------------"

# 1. Requisitos
VERSAO_MAC=$(sw_vers -productVersion)
[[ "${VERSAO_MAC%%.*}" -ge 14 ]] || erro "A Beira precisa do macOS 14 ou mais novo (este Mac tem o $VERSAO_MAC)."

# 2. Acha ou compila o app
ORIGEM=""
if [[ -d "$AQUI/Beira.app" ]]; then
  ORIGEM="$AQUI/Beira.app"
elif [[ -x "$AQUI/../build.sh" ]]; then
  command -v swift >/dev/null || erro "Para compilar preciso das Ferramentas de Linha de Comando da Apple. Rode: xcode-select --install"
  diz "Compilando a Beira (leva cerca de um minuto)…"
  BEIRA_SEM_ASSINAR=1 "$AQUI/../build.sh" >/dev/null || erro "A compilação falhou. Rode ./build.sh para ver o motivo."
  ORIGEM="${BEIRA_SAIDA:-$AQUI/../build}/Beira.app"
fi
[[ -d "$ORIGEM" ]] || erro "Não achei a Beira.app ao lado deste instalador."
VERSAO=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ORIGEM/Contents/Info.plist" 2>/dev/null || echo "?")

diz "Vou instalar a Beira $VERSAO em $DESTINO."
if [[ ! -f "$CHAVEIRO" ]]; then
  diz "Também crio a assinatura \"$NOME\", só deste Mac, para ele não esquecer"
  diz "as permissões da Beira a cada atualização."
fi
if [[ "${1:-}" != "--sim" && -t 0 ]]; then
  diz ""
  read "?Aperte Enter para continuar, ou feche esta janela para cancelar. "
fi
diz ""

# 3. Assinatura
NOVA_ASSINATURA=""
[[ -f "$CHAVEIRO" ]] || NOVA_ASSINATURA=1
criar_assinatura || erro "Não consegui criar a assinatura local."
[[ -n "$NOVA_ASSINATURA" ]] && ok "Assinatura \"$NOME\" criada" || ok "Assinatura \"$NOME\" já existia"

PREPARO=$(mktemp -d)
ditto "$ORIGEM" "$PREPARO/Beira.app"
assinar "$PREPARO/Beira.app" || erro "Não consegui assinar o app."
ok "App assinado"

# 4. Instala
[[ -w "$DESTINO" ]] || erro "Sem permissão para escrever em $DESTINO."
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
ok "Beira $VERSAO em $DESTINO"

# 5. Permissões antigas, presas a uma assinatura que não vale mais, só atrapalham: o Mac mostra
#    "ligado" e bloqueia. Apaga só as da Beira, e só quando a assinatura mudou.
if [[ "$ANTES" != "$AGORA" && -z "$TESTE" ]]; then
  tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
  tccutil reset AppleEvents "$ID" >/dev/null 2>&1 || true
  ok "Permissões antigas da Beira apagadas (o Mac vai pedir de novo, pela última vez)"
else
  ok "Permissões mantidas"
fi

# 6. Abre na configuração
if [[ -z "$TESTE" ]]; then
  if [[ "$ANTES" != "$AGORA" ]]; then
    open "$DESTINO/Beira.app" --args --configurar
    diz ""
    diz "Pronto. A Beira abriu na tela de configuração: libere as permissões por lá."
  else
    open "$DESTINO/Beira.app"
    diz ""
    diz "Pronto. Beira atualizada, com as mesmas permissões."
  fi
fi
diz ""
