#!/bin/bash
# Restaura o Whisper Base embutido (o .bin de 147 MB não vive no git e some em
# limpezas de disco — aconteceu em agosto/2026, aqui e no Redoma-iOS ao mesmo
# tempo, travando os dois repos).
# Uso: ./Scripts/restore-models.sh
set -euo pipefail

cd "$(dirname "$0")/.."
DIR="App/BundledModels"
mkdir -p "$DIR"

BIN="$DIR/w-base-ggml-base.bin"
ENCODER="$DIR/w-base-ggml-base-encoder.mlmodelc"

if [ -f "$BIN" ]; then
  echo "✓ modelo já está aqui ($(du -h "$BIN" | cut -f1))"
else
  echo "→ baixando Whisper Base (~147 MB)…"
  curl -L --progress-bar -o "$BIN" \
    https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin
  echo "✓ $BIN"
fi

if [ -d "$ENCODER" ]; then
  echo "✓ encoder CoreML já está aqui"
else
  echo "→ baixando encoder CoreML (Neural Engine)…"
  TMP="$(mktemp -d)"
  trap 'rm -rf "$TMP"' EXIT
  curl -L --progress-bar -o "$TMP/encoder.zip" \
    https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-encoder.mlmodelc.zip
  unzip -q -o "$TMP/encoder.zip" -d "$TMP"
  mv "$TMP/ggml-base-encoder.mlmodelc" "$ENCODER"
  echo "✓ $ENCODER"
fi

echo "Pronto. Sem esses dois o app builda, mas não transcreve on-device."
