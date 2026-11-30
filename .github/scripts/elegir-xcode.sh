#!/bin/bash
# Elige el Xcode estable más reciente instalado en el runner de GitHub
# y lo deja en DEVELOPER_DIR para los pasos siguientes.
set -euo pipefail
xcode=$(ls -d /Applications/Xcode_*.app 2>/dev/null | grep -viE 'beta|rc' | sort -V | tail -1)
if [ -z "$xcode" ]; then xcode=/Applications/Xcode.app; fi
echo "DEVELOPER_DIR=$xcode/Contents/Developer" >> "$GITHUB_ENV"
DEVELOPER_DIR="$xcode/Contents/Developer" xcodebuild -version
