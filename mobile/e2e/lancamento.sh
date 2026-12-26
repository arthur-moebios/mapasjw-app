#!/usr/bin/env bash
# Versão de lançamento por cima da conta conectada. Uso: lancamento.sh <pasta de saída> (APKs em $RUNNER_TEMP)
set -euo pipefail
saida="$1"; app="br.com.mapasjw.cartas"; mkdir -p "$saida"
serial="$(adb devices | awk 'NR>1 && $2=="device"{print $1; exit}')"
adb -s "$serial" install -r -g "$RUNNER_TEMP/entrar.apk"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACCESS_BACKGROUND_LOCATION POST_NOTIFICATIONS; do adb -s "$serial" shell pm grant "$app" "android.permission.$p" || true; done
adb -s "$serial" shell settings put secure location_mode 3 || true
# O emulador mostra avisos dele mesmo ("Pixel Launcher isn't responding") por cima do app.
adb -s "$serial" shell settings put global hide_error_dialogs 1 || true
adb -s "$serial" reverse tcp:8099 tcp:8099
python3 mobile/e2e/servidor.py android "$serial" "$saida" & servidor=$!
trap 'adb -s "$serial" logcat -d > "$saida/logcat.txt" 2>/dev/null || true; kill $servidor 2>/dev/null || true' EXIT
sleep 2
adb -s "$serial" shell am start -W -n "$app/.MainActivity"
for _ in $(seq 60); do [ -f "$saida/resultado.json" ] && break; sleep 3; done
python3 mobile/e2e/lancamento.py "$serial" "$RUNNER_TEMP/lancamento.apk" "$saida"
