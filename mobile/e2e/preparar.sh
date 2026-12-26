#!/usr/bin/env bash
# Deixa o app pronto para o roteiro SÓ nesta máquina de prova. O integration_test não fica no pubspec do app
# porque, no iPhone, plugin de dev_dependencies entra ligado também na versão publicada.
set -euo pipefail
raiz="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$raiz/flutter/integration_test"
cp "$raiz"/e2e/roteiro/*.dart "$raiz/flutter/integration_test/"
cd "$raiz/flutter"
flutter pub add 'dev:integration_test:{"sdk":"flutter"}'
flutter analyze --fatal-infos integration_test
