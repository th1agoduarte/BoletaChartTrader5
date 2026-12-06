#!/usr/bin/env bash
# Copia a boleta para o MT5 (Wine) e compila com o MetaEditor.
# Uso:
#   ./compilar.sh          compila e instala no MT5 local (para testar)
#   ./compilar.sh --dist   idem + gera dist/BoletaChartTrading-v<versão>.ex5 para distribuir
# Variáveis opcionais: WINEPREFIX, TERMINAL (pasta do MT5), WINE (binário do wine)
set -euo pipefail

DIST=0
[ "${1:-}" = "--dist" ] && DIST=1

AQUI="$(cd "$(dirname "$0")" && pwd)"
export WINEPREFIX="${WINEPREFIX:-$HOME/.wine}"
export WINEDEBUG=-all
TERMINAL="${TERMINAL:-$WINEPREFIX/drive_c/Program Files/Tickmill MT5 Terminal}"
DESTINO="$TERMINAL/MQL5/Experts/Boleta"
ARQ="BoletaChartTrading"

# Usa o mesmo Wine do MT5 que estiver aberto (versões diferentes não conversam)
if [ -z "${WINE:-}" ]; then
  WS="$(ps -eo args | awk '$1 ~ /wineserver$/ {print $1; exit}')"
  if [ -n "$WS" ] && [ -x "$(dirname "$(realpath "$WS")")/wine" ]; then
    WINE="$(dirname "$(realpath "$WS")")/wine"
  else
    WINE=wine
  fi
fi
echo "Usando: $WINE ($("$WINE" --version))"

mkdir -p "$DESTINO"
# MetaEditor lê UTF-8 com BOM sem estragar os acentos
printf '\xEF\xBB\xBF' > "$DESTINO/$ARQ.mq5"
sed '1s/^\xEF\xBB\xBF//' "$AQUI/$ARQ.mq5" >> "$DESTINO/$ARQ.mq5"
rm -f "$DESTINO/$ARQ.log" "$DESTINO/$ARQ.ex5"

# caminho relativo à pasta do terminal: o MetaEditor não aceita espaços no /compile via Wine
( cd "$TERMINAL" && "$WINE" MetaEditor64.exe \
    "/compile:MQL5\\Experts\\Boleta\\$ARQ.mq5" \
    "/log:MQL5\\Experts\\Boleta\\$ARQ.log" ) || true

if [ -f "$DESTINO/$ARQ.log" ]; then
  iconv -f UTF-16LE -t UTF-8 "$DESTINO/$ARQ.log" | tr -d '\r' | sed '1s/^\xEF\xBB\xBF//'
fi
if [ ! -f "$DESTINO/$ARQ.ex5" ]; then
  echo "FALHOU: .ex5 não foi gerado" >&2
  exit 1
fi
echo "OK: $DESTINO/$ARQ.ex5"

if [ "$DIST" = 1 ]; then
  VERSAO="$(sed -n 's/^#property version *"\([^"]*\)".*/\1/p' "$AQUI/$ARQ.mq5")"
  mkdir -p "$AQUI/dist"
  cp "$DESTINO/$ARQ.ex5" "$AQUI/dist/$ARQ-v$VERSAO.ex5"
  echo "Distribuição: $AQUI/dist/$ARQ-v$VERSAO.ex5"
fi
