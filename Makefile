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

.PHONY: help test comparar-taylor exportar-taylor traer-taylor exportar-fit icono project build build-ios run instalar demo pantallas galeria galeria-png captura capturas logs lint format clean puertos rutas-garmin

help:            ## Lista los comandos
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-10s %s\n", $$1, $$2}'

test:            ## Tests de SommetKit (sin hardware)
	cd $(PAQUETE) && swift test

TAYLOR := $(HOME)/Library/Containers/studio.martillo.taylorzwift/Data/Library/Application Support/Actividades

comparar-taylor: ## Compara métricas y forma (CTL/ATL) con taylor-zwift e intervals.icu (no guarda nada en git)
	@mkdir -p build
	@defaults export studio.martillo.taylorzwift - | plutil -extract intervalsRecientes raw -o - - | base64 -d > build/intervals-recientes.json
	@defaults export studio.martillo.taylorzwift - | plutil -extract intervalsForma raw -o - - | base64 -d > build/intervals-forma.json
	cd $(PAQUETE) && SOMMET_ACTIVIDADES_TAYLOR="$(TAYLOR)" SOMMET_INTERVALS_RECIENTES="$(CURDIR)/build/intervals-recientes.json" \
		SOMMET_INTERVALS_FORMA="$(CURDIR)/build/intervals-forma.json" \
		SOMMET_FTP_INTERVALS=$${FTP:-185} swift test --filter 'ComparacionTaylor|ComparacionForma' 2>&1 | grep -v -E '^\[|^Building|^Compiling|^Write|^Emitting|^Linking|^Planning|^Build'

exportar-taylor: ## Deja tus actividades y tu perfil de taylor-zwift en el Escritorio para importarlos en SOMMET
	tools/exportar-taylor.sh

traer-taylor:    ## Copia la clave de intervals.icu y la semana del plan de taylor-zwift a SOMMET (cierra SOMMET antes)
	tools/traer-de-taylor.sh

exportar-fit:    ## Convierte tus actividades de taylor-zwift en .fit (Escritorio) para probarlos en intervals.icu y Garmin Connect
	@test -d "$(HOME)/Desktop/SOMMET-desde-taylor" || tools/exportar-taylor.sh
	cd $(PAQUETE) && SOMMET_EXPORTACION_TAYLOR="$(HOME)/Desktop/SOMMET-desde-taylor" SOMMET_FIT_SALIDA="$(HOME)/Desktop/SOMMET-fit" \
		swift test --filter ExportarFITReal 2>&1 | grep -E '^FIT|✘|passed|failed'
	@echo "Archivos .fit en ~/Desktop/SOMMET-fit"

icono:           ## Regenera el icono de la app (App/Resources/Assets.xcassets) desde tools/generar-icono.swift
	swift tools/generar-icono.swift App/Resources/Assets.xcassets/AppIcon.appiconset

puertos:         ## Regenera los perfiles de los puertos (App/Resources/Puertos) desde tools/puertos.json (OpenStreetMap + Copernicus)
	python3 -I tools/generar-puertos.py

CSV ?= $(HOME)/Desktop/Activities.csv
rutas-garmin:    ## Rutas aproximadas (perfil inventado) desde el CSV de actividades de Garmin Connect: make rutas-garmin CSV=…
	python3 -I tools/rutas-desde-garmin-csv.py "$(CSV)" "$(HOME)/Library/Containers/app.sommet.Sommet/Data/Library/Application Support/Rutas"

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

RELEASE := $(DERIVED)/Build/Products/Release/Sommet.app

instalar: project ## Compila la versión final y la copia a /Applications (se abre como cualquier app)
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release -destination 'platform=macOS,arch=arm64' \
		-derivedDataPath $(DERIVED) -quiet build
	@pkill -x Sommet 2>/dev/null || true
	rm -rf /Applications/Sommet.app
	ditto "$(RELEASE)" /Applications/Sommet.app
	@echo "✅ Instalada en /Applications/Sommet.app (mismos datos que make run)"
	open /Applications/Sommet.app

demo: build      ## Abre la app en modo demo (dispositivos simulados)
	@pkill -x Sommet 2>/dev/null || true
	open $(APP) --args -demo

pantallas: build ## Guarda cada pantalla (día y noche, modo demo) en build/pantallas/
	@pkill -x Sommet 2>/dev/null || true
	@rm -rf "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/pantallas" build/pantallas
	@rm -rf "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/taylor"
	@if [ -d "$(HOME)/Desktop/SOMMET-desde-taylor" ]; then cp -R "$(HOME)/Desktop/SOMMET-desde-taylor" "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/taylor"; fi
	$(APP)/Contents/MacOS/Sommet -demo -importarTaylor taylor -capturarPantallas pantallas >/dev/null 2>&1
	@rm -rf "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/taylor" "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/Sesiones"
	@mkdir -p build/pantallas
	@cp "$(HOME)/Library/Containers/app.sommet.Sommet/Data/tmp/pantallas/"*.png build/pantallas/
	@echo "Pantallas en build/pantallas/ (los campos de texto salen en amarillo: no se pueden dibujar fuera de la ventana)"

galeria: build   ## Abre la galería de componentes de marca (día y noche)
	@pkill -x Sommet 2>/dev/null || true
	open $(APP) --args -galeria

galeria-png:     ## Guarda la galería como imagen en build/galeria.png (sin abrir la app)
	@mkdir -p build
	cd $(PAQUETE) && SOMMET_GALERIA_PNG=$(CURDIR)/build/galeria.png swift test --filter GaleriaTests
	@echo "Galería en build/galeria.png"

captura: build   ## Abre la app en modo captura: conecta rodillo y mandos y apunta cada mensaje en bruto
	@pkill -x Sommet 2>/dev/null || true
	open $(APP) --args -captura
	@echo "Pedalea y pulsa todos los botones de los dos mandos unos 3 minutos; luego: make capturas"

capturas:        ## Guarda en build/capturas.txt lo capturado en la última hora
	@mkdir -p build
	/usr/bin/log show --last 1h --style compact --predicate 'subsystem == "app.sommet" AND category == "bluetooth"' > build/capturas.txt
	@echo "$$(grep -c 'CAPTURA' build/capturas.txt) mensajes en build/capturas.txt"

logs:            ## Logs en vivo del subsistema app.sommet
	/usr/bin/log stream --style compact --level debug --predicate 'subsystem == "app.sommet"'

lint:            ## Comprueba formato y avisos (swift-format)
	xcrun swift-format lint --strict --recursive --parallel $(FUENTES)

format:          ## Aplica el formato (swift-format)
	xcrun swift-format format --in-place --recursive --parallel $(FUENTES)

clean:           ## Borra lo compilado
	rm -rf build $(PAQUETE)/.build
