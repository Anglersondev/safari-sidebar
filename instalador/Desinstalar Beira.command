#!/bin/zsh
# Desinstala a Beira. Dois cliques no Finder.
# Fecha a Beira, manda o app para a Lixeira e apaga as permissões dela.
# As abas salvas só são apagadas se você pedir.
# Para testes: BEIRA_DESTINO, BEIRA_DADOS, BEIRA_LIXEIRA e BEIRA_TESTE=1.
set -euo pipefail

ID="app.beira.sidebar"
DESTINO="${BEIRA_DESTINO:-/Applications}"
DADOS="${BEIRA_DADOS:-$HOME/Library/Application Support/Beira}"
LIXEIRA="${BEIRA_LIXEIRA:-$HOME/.Trash}"
TESTE="${BEIRA_TESTE:-}"

diz() { print -r -- "$@"; }
ok()  { print -r -- "  ✓ $@"; }
lixo() { [[ -e "$1" ]] || return 0; mkdir -p "$LIXEIRA"; mv "$1" "$LIXEIRA/${1:t} $(date +%Y-%m-%d\ %H.%M.%S)"; }

diz ""
diz "Desinstalar a Beira"
diz "-------------------"
APAGAR_DADOS="${1:-}"
if [[ -t 0 && -z "$APAGAR_DADOS" ]]; then
  read "?Aperte Enter para desinstalar, ou feche esta janela para cancelar. "
  read "r?Apagar também as abas salvas e os ajustes? [s/N] "
  [[ "$r" == [sS]* ]] && APAGAR_DADOS="--tudo"
fi
diz ""

if [[ -z "$TESTE" ]]; then
  osascript -e "tell application id \"$ID\" to quit" >/dev/null 2>&1 || true
  sleep 1; pkill -x Beira 2>/dev/null || true
  tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
  tccutil reset AppleEvents "$ID" >/dev/null 2>&1 || true
  ok "Beira fechada e permissões apagadas"
fi

lixo "$DESTINO/Beira.app"; ok "App movido para a Lixeira"

if [[ "$APAGAR_DADOS" == "--tudo" ]]; then
  CHAVEIRO="$DADOS/assinatura/beira-assinatura.keychain-db"
  [[ -f "$CHAVEIRO" ]] && security delete-keychain "$CHAVEIRO" >/dev/null 2>&1 || true
  lixo "$DADOS"
  [[ -z "$TESTE" ]] && defaults delete "$ID" >/dev/null 2>&1 || true
  ok "Abas salvas, ajustes e assinatura local movidos para a Lixeira"
else
  ok "Abas salvas e ajustes mantidos em: $DADOS"
fi
diz ""
diz "Pronto. Se a Beira estava para abrir ao ligar o Mac, o sistema tira ela da lista sozinho."
diz ""
