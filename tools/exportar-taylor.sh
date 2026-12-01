#!/bin/bash
# Copia las actividades y el perfil de taylor-zwift a una carpeta que SOMMET puede importar
# (Ajustes → Importar de taylor-zwift). SOMMET no puede leer directamente los datos de otra app.
# Los datos se quedan en este Mac: no van a git.
set -euo pipefail
origen="$HOME/Library/Containers/studio.martillo.taylorzwift/Data/Library/Application Support/Actividades"
destino="${1:-$HOME/Desktop/SOMMET-desde-taylor}"

if [ ! -d "$origen" ]; then
    echo "No encuentro las actividades de taylor-zwift en: $origen" >&2
    exit 1
fi
mkdir -p "$destino"
cp "$origen"/*.json "$destino"/

# Perfil: FTP, peso, FC máxima y desarrollo de las preferencias de taylor-zwift.
defaults export studio.martillo.taylorzwift - | python3 -I -c '
import json, plistlib, sys
p = plistlib.loads(sys.stdin.buffer.read())
perfil = {"ftp": p.get("ftp"), "pesoKg": p.get("pesoKg"), "fcMax": p.get("intervalsFCMax"), "desarrollo": p.get("desarrollo")}
json.dump({k: v for k, v in perfil.items() if v is not None}, sys.stdout)
' > "$destino/perfil.json"

n=$(ls "$destino"/*.json | grep -v -c -E "/(indice|perfil)\.json$")
echo "✅ $n actividades y el perfil en: $destino"
echo "   Ahora, en SOMMET: Ajustes → Importar de taylor-zwift → elige esa carpeta."
