#!/bin/bash
# Trae de taylor-zwift lo que SOMMET necesita para entrenar con el plan, sin escribir nada en disco
# ni en git:
#   1. La clave de intervals.icu: del llavero de taylor-zwift al de SOMMET (servicio app.sommet).
#   2. En qué semana del plan de invierno estás y qué sesiones moviste de día.
# Cierra SOMMET antes (las preferencias se leen al abrir). macOS puede pedirte permiso para leer
# la clave de taylor-zwift y, la primera vez, para que SOMMET lea la suya.
set -euo pipefail
taylor="studio.martillo.taylorzwift"
prefs_sommet="$HOME/Library/Containers/app.sommet.Sommet/Data/Library/Preferences/app.sommet.Sommet"

if pgrep -x Sommet >/dev/null; then
    echo "Cierra SOMMET antes de traer los datos (⌘Q) y vuelve a intentarlo." >&2
    exit 1
fi

# 1. Clave de intervals.icu.
if clave=$(security find-generic-password -s "$taylor" -a intervals.icu -w 2>/dev/null) && [ -n "$clave" ]; then
    apps=()
    for app in /Applications/Sommet.app "$PWD/build/DerivedData/Build/Products/Debug/Sommet.app"; do
        [ -d "$app" ] && apps+=(-T "$app")
    done
    security add-generic-password -U -s app.sommet -a intervals.icu -l "SOMMET · intervals.icu" \
        ${apps[@]+"${apps[@]}"} -w "$clave"
    unset clave
    echo "✅ Clave de intervals.icu copiada al llavero de SOMMET."
else
    echo "⚠️  No encuentro la clave de intervals.icu de taylor-zwift. Ponla a mano en Ajustes → Conexiones." >&2
fi

# 2. Inicio del plan y sesiones movidas.
defaults export "$taylor" - | python3 -I -c '
import plistlib, subprocess, sys
p = plistlib.loads(sys.stdin.buffer.read())
destino = sys.argv[1]
inicio = p.get("planEnIntervals") or p.get("inicioPlan")
if inicio is None:
    print("⚠️  taylor-zwift no tiene fecha de inicio del plan: elige la semana en SOMMET → Plan.")
    sys.exit(0)
subprocess.run(["defaults", "write", destino, "inicioPlan", "-float", str(float(inicio))], check=True)
movidas = p.get("sesionesMovidas") or {}
args = []
for k, v in movidas.items():
    args += [k, v]
subprocess.run(["defaults", "write", destino, "sesionesMovidas", "-dict"] + args, check=True)
print(f"✅ Plan de invierno: inicio y {len(movidas)} sesiones movidas.")
' "$prefs_sommet"
