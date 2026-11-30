# Atajos para trabajar desde la terminal sin abrir Xcode.
# Usa el Xcode de /Applications aunque xcode-select apunte a las Command Line Tools.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

XCODEGEN ?= xcodegen
PROJECT  := Sommet.xcodeproj
SCHEME   := Sommet
DERIVED  := build/DerivedData
APP      := $(DERIVED)/Build/Products/Debug/Sommet.app
PAQUETE  := Packages/SommetKit
FUENTES  := App/Sources $(PAQUETE)/Package.swift $(PAQUETE)/Sources $(PAQUETE)/Tests

.PHONY: help test project build build-ios run demo logs lint format clean

help:            ## Lista los comandos
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-10s %s\n", $$1, $$2}'

test:            ## Tests de SommetKit (sin hardware)
	cd $(PAQUETE) && swift test

project:         ## Regenera Sommet.xcodeproj desde project.yml
	@command -v $(XCODEGEN) >/dev/null 2>&1 || { echo "Falta XcodeGen: brew install xcodegen"; exit 1; }
	$(XCODEGEN) generate --quiet

build: project   ## Compila la app de Mac
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS,arch=arm64' \
		-derivedDataPath $(DERIVED) -quiet build

build-ios: project ## Comprueba que compila para iPhone/iPad (sin firmar)
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'generic/platform=iOS' \
		-derivedDataPath $(DERIVED) -quiet CODE_SIGNING_ALLOWED=NO build

run: build       ## Regenera, compila y abre la app de Mac
	@pkill -x Sommet 2>/dev/null || true
	open $(APP)

demo: build      ## Abre la app en modo demo (dispositivos simulados)
	@pkill -x Sommet 2>/dev/null || true
	open $(APP) --args -demo

logs:            ## Logs en vivo del subsistema app.sommet
	/usr/bin/log stream --style compact --level debug --predicate 'subsystem == "app.sommet"'

lint:            ## Comprueba formato y avisos (swift-format)
	xcrun swift-format lint --strict --recursive --parallel $(FUENTES)

format:          ## Aplica el formato (swift-format)
	xcrun swift-format format --in-place --recursive --parallel $(FUENTES)

clean:           ## Borra lo compilado
	rm -rf build $(PAQUETE)/.build
