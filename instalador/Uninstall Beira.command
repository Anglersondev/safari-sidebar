#!/bin/zsh
# Desinstala a Beira. Dois cliques no Finder.
# Fecha a Beira, manda o app para a Lixeira e apaga as permissões dela.
# As abas salvas só são apagadas se você pedir.
# Para testes: BEIRA_IDIOMA (ex.: ja), BEIRA_DESTINO, BEIRA_DADOS, BEIRA_LIXEIRA e BEIRA_TESTE=1.
set -euo pipefail

ID="app.beira.sidebar"
DESTINO="${BEIRA_DESTINO:-/Applications}"
DADOS="${BEIRA_DADOS:-$HOME/Library/Application Support/Beira}"
LIXEIRA="${BEIRA_LIXEIRA:-$HOME/.Trash}"
TESTE="${BEIRA_TESTE:-}"

diz() { print -r -- "$@"; }
ok()  { print -r -- "  ✓ $@"; }
# Textos em inglês, ou no idioma escolhido nos Ajustes da Beira ("auto" = o do Mac). Vêm do próprio app.
TEXTOS=""
achar_textos() {
  local r="$1/Contents/Resources" l b
  local -a pref; pref=("${BEIRA_IDIOMA:-$(defaults read "$ID" idioma 2>/dev/null || echo en)}")
  [[ "$pref[1]" == auto ]] && pref=(${(f)"$(defaults read -g AppleLanguages 2>/dev/null | sed -n 's/^ *"\{0,1\}\([A-Za-z0-9-]*\)"\{0,1\},\{0,1\}$/\1/p')"})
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
lixo() { [[ -e "$1" ]] || return 0; mkdir -p "$LIXEIRA"; mv "$1" "$LIXEIRA/${1:t} $(date +%Y-%m-%d\ %H.%M.%S)"; }

for a in "$DESTINO/Beira.app" "${0:A:h}/Beira.app"; do
  [[ -z "$TEXTOS" && -d "$a" ]] && achar_textos "$a"
done
# O app sai daqui a pouco, então os textos do fim são lidos agora.
MOVIDO=$(t i17 "App moved to the Trash")
MANTIDOS=$(t i18 "Saved tabs and settings kept")
APAGADOS=$(t i19 "Saved tabs and settings moved to the Trash")
FIM=$(t i20 "Done.")

diz ""
diz "$(t i15 "Uninstall Beira")"
diz "-------------------"
APAGAR_DADOS="${1:-}"
if [[ -t 0 && -z "$APAGAR_DADOS" ]]; then
  diz "$(t i05 "Press Enter to continue, or close this window to cancel.")"
  print -rn -- "$(t i16 "To also delete saved tabs and settings, type 1 and Enter. To keep them, just press Enter.") "
  read r
  [[ "$r" == 1* ]] && APAGAR_DADOS="--tudo"
fi
diz ""

if [[ -z "$TESTE" ]]; then
  osascript -e "tell application id \"$ID\" to quit" >/dev/null 2>&1 || true
  sleep 1; pkill -x Beira 2>/dev/null || true
  tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
  tccutil reset AppleEvents "$ID" >/dev/null 2>&1 || true
fi

lixo "$DESTINO/Beira.app"; ok "$MOVIDO"

if [[ "$APAGAR_DADOS" == "--tudo" ]]; then
  CHAVEIRO="$DADOS/assinatura/beira-assinatura.keychain-db"
  [[ -f "$CHAVEIRO" ]] && security delete-keychain "$CHAVEIRO" >/dev/null 2>&1 || true
  lixo "$DADOS"
  [[ -z "$TESTE" ]] && defaults delete "$ID" >/dev/null 2>&1 || true
  ok "$APAGADOS"
else
  ok "$MANTIDOS ($DADOS)"
fi
diz ""
diz "$FIM"
diz ""
