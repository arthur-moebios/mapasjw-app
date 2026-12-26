#!/usr/bin/env bash
# Espera o roteiro terminar (resultado.json), roda as provas de fora do app e devolve 0 só se tudo passou.
# Uso: aguardar.sh ios|android <pasta de saída>
set -uo pipefail
plataforma="$1"; saida="$2"; limite="${LIMITE:-1100}"
for _ in $(seq "$((limite / 3))"); do [ -f "$saida/resultado.json" ] && break; sleep 3; done
[ -f "$saida/resultado.json" ] || { echo "O roteiro não terminou em ${limite}s."; tail -60 "$saida/servidor.log"; exit 1; }
if [ "${SO_ROTEIRO:-0}" != 1 ]; then python3 "$(dirname "$0")/depois.py" "$plataforma" "$saida" || true; fi
cat "$saida/resultado.json"
python3 -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))['ok'] else 1)" "$saida/resultado.json"
