#!/usr/bin/env bash
# Põe um QR de cartão (fictício) na frente da câmera do emulador, na cena virtual. Rodar antes de ligar o emulador.
set -euo pipefail
raiz="$(cd "$(dirname "$0")" && pwd)"
cena="$ANDROID_HOME/emulator/resources"
cp "$raiz/qr-cartao.png" "$cena/qr-cartao.png"
printf '\nposter qr\nsize 1 1\nposition 0 0 -1.6\nrotation 0 0 0\ndefault qr-cartao.png\n' >> "$cena/Toren1BD.posters"
