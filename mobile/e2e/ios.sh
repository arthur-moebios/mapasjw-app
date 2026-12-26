#!/usr/bin/env bash
# Roda um roteiro de integration_test num iPhone simulado. Uso: ios.sh <roteiro.dart> <pasta de saída>
set -euo pipefail
roteiro="$1"; saida="$2"; app="br.com.mapasjw.cartas"
raiz="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$saida"

runtime="$(xcrun simctl list runtimes -j | python3 -c "import json,sys; r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS']; print(sorted(r,key=lambda x:[int(n) for n in x['version'].split('.')])[-1]['identifier'])")"
tipo="$(xcrun simctl list devicetypes -j | python3 -c "import json,sys; t=[x for x in json.load(sys.stdin)['devicetypes'] if x['name'] in ('iPhone 16','iPhone 15','iPhone 17')]; print(t[-1]['identifier'])")"
echo "runtime=$runtime tipo=$tipo"
udid="$(xcrun simctl create mapasjw-e2e "$tipo" "$runtime")"
xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array pt-BR || true
xcrun simctl spawn "$udid" defaults write -g AppleLocale -string pt_BR || true

cd "$raiz/flutter"
flutter build ios --simulator --debug -t "$roteiro" --dart-define=MAPASJW_API_BASE_URL=http://127.0.0.1:8099/api
xcrun simctl install "$udid" build/ios/iphonesimulator/Runner.app
for p in ${PERMISSOES:-location-always}; do xcrun simctl privacy "$udid" grant "$p" "$app"; done

python3 "$raiz/e2e/servidor.py" ios "$udid" "$saida" & servidor=$!
trap 'kill $servidor 2>/dev/null || true; xcrun simctl shutdown "$udid" 2>/dev/null || true' EXIT
sleep 2
xcrun simctl launch --console-pty "$udid" "$app" > "$saida/app.log" 2>&1 & 
bash "$raiz/e2e/aguardar.sh" ios "$saida"
