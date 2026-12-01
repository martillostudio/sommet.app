# CLAUDE.md — SOMMET

Instrucciones permanentes para Claude Code en este repo. Léelas al empezar cada sesión, junto con `docs/plan-implementacion.md`.

## Qué es SOMMET

Entrenador de rodillo para Mac (principal), iPad e iPhone. Controla un Wahoo Kickr Core 2 (FTMS), lee dos Zwift Click V2 y una banda de pecho, sigue entrenos estructurados y un plan adaptativo, guarda cada sesión y la sube a intervals.icu. **No es un simulador 3D.** Uso propio por ahora, pero construida «lista para cualquiera»: sin cuentas ni servidor propio, y todo configurable (nada cableado a un usuario o a una bici).

Idioma de la app, de los commits y de la documentación: **español**.

## Stack (cerrado; no proponer alternativas sin que se pida)

- **Swift 6** (comprobación estricta de concurrencia) + **SwiftUI**. Una sola app multiplataforma: macOS nativo (no Catalyst), iPadOS e iOS.
- Mínimos: **macOS 14, iOS/iPadOS 17**.
- Estado de la UI: `@Observable`. Persistencia: **SwiftData**, con el esquema listo para CloudKit (ver «Datos»).
- Bluetooth: **CoreBluetooth**, sin librerías de terceros.
- Sin dependencias externas. `garmin/fit-swift-sdk` está **descartado**: su licencia (FIT Protocol License Agreement) prohíbe distribuirlo bajo licencias como la GPL; el `.fit` lo escribe un codificador propio en `SommetFIT` (decisión del 30-nov-2026). Para añadir cualquier dependencia, pregunta antes.
- Proyecto generado con **XcodeGen** (`project.yml`). No edites el `.xcodeproj` a mano: edita `project.yml` y regenera.
- Licencia GPL-3.0.

## Estructura

```
sommet-app/
├── CLAUDE.md
├── README.md · LICENSE · Makefile · project.yml
├── App/                      ← solo SwiftUI: pantallas y composición
│   ├── Sources/
│   │   ├── SommetApp.swift
│   │   └── Features/{Hoy,Entrenar,Plan,Historial,Ajustes,Rodaje,Onboarding,Resumen}/
│   └── Resources/{Fonts,Sounds,Localizable.xcstrings}
├── Packages/SommetKit/       ← paquete Swift local
│   ├── Package.swift
│   ├── Sources/
│   │   ├── SommetKit/        ← LÓGICA PURA: protocolos (bytes↔structs), física, marchas,
│   │   │                        entrenos, sesión, métricas, plan, formatos (.zwo, .gpx)
│   │   ├── SommetBluetooth/  ← capa fina de CoreBluetooth + dispositivos simulados
│   │   ├── SommetData/       ← modelos SwiftData y repositorios
│   │   ├── SommetDesign/     ← tokens de marca y componentes SwiftUI
│   │   ├── SommetConnectors/ ← intervals.icu, Strava, Garmin, cola de subidas
│   │   └── SommetFIT/        ← codificador FIT propio (sin el SDK de Garmin)
│   └── Tests/…               ← un target de tests por módulo
├── tools/                    ← scripts fuera de la app (p. ej. generar perfiles de puertos)
└── docs/                     ← producto, pantallas, datos, decisiones, plan
```

## Reglas de arquitectura

1. **Regla de oro:** lo que traduce bytes, calcula o decide **no importa CoreBluetooth, SwiftUI ni SwiftData**. Vive en `SommetKit` y se prueba con tests. `SommetBluetooth` solo mueve bytes entre CoreBluetooth y `SommetKit`.
2. Todo dispositivo se usa a través de un protocolo (`TrainerDevice`, `HeartRateDevice`, `ControllerDevice`) con **una implementación real y otra simulada**. La app se puede usar entera en «modo demo» sin hardware: así se desarrolla la UI y así se hacen las capturas.
3. Las vistas no contienen lógica de negocio: leen modelos `@Observable` y llaman a sus métodos.
4. Tiempo inyectable (`Clock`) en todo lo que dependa del tiempo (sesión, reconexiones, plan), para poder testearlo sin esperar.
5. Sin `print`: usa `Logger` (subsistema `app.sommet`, una categoría por módulo). `make logs` lo filtra.
6. Los errores que puede ver el usuario se escriben en español y dicen qué hacer («Cierra Zwift o MyWhoosh: el rodillo ya tiene otra app al mando»).

## Marca (manual SOMMET; aplícalo siempre)

- Colores, tipografías y componentes **solo** desde `SommetDesign`. Nunca valores de color sueltos en una vista. Nada de Material ni de estilos por defecto llamativos.
- Base: papel `#FFFFFF`, negro `#141414`, filete `#D9D9D6`, grises 20/40/60/80 `#C2C2BF #A8A8A5 #6E6E6B #3C3C3A`.
- Modo noche: fondo `#0F0F0E`, superficies `#181817` / `#232322`, filete `#2E2E2C`, texto `#E8E7E3` / `#A8A8A5` / `#6E6E6B`. Nunca negro ni blanco puros de noche.
- **Una señal por estación**, que solo marca «ahora» y ocupa como máximo el 2 % de la pantalla (un píxel cuadrado, una cápsula o una barra). Día: Hielo `#3874AE`, Brote `#5E9E3A`, Sol `#E3AE2B`, Teja `#BF5129`. Noche: `#5E97D1`, `#7DB956`, `#E3AE2B`, `#DB6A40`. La estación se calcula por fecha.
- Tipografía: Geist Sans 400/500 (nunca bold ni itálica) para hablar; Geist Mono en mayúsculas para etiquetas y datos; **Geist Pixel Square para una sola cifra protagonista por pantalla** (desde 56 pt).
- Cifras tabulares, coma decimal, espacio antes de la unidad (`185 W`, `92 rpm`, `3,4 %`).
- Iconos: retícula de 24, trazo 1,5, puntas rectas. Píxeles siempre cuadrados, nunca círculos.
- Gráfico principal: perfil de etapa en barras con «ESTÁS AQUÍ» en la señal.
- Diseño de referencia: lienzo «SOMMET — App» (Fase 1). Si una pantalla no está diseñada, haz la versión más sobria posible y apúntalo en `docs/decisiones.md`.

## Datos

- La app funciona **entera sin red**. Las subidas van a una cola que reintenta.
- Modelos SwiftData compatibles con CloudKit desde el primer día: todas las propiedades opcionales o con valor por defecto, relaciones opcionales, sin `@Attribute(.unique)`. La sincronización se activará cuando haya cuenta de desarrollador de pago.
- Las muestras por segundo de una sesión **no** van a SwiftData: se escriben de forma incremental en un archivo por sesión (sobrevive a un cierre inesperado) y SwiftData guarda el resumen y la ruta del archivo.
- Secretos (clave de intervals.icu, tokens) en el **Llavero**, nunca en SwiftData ni en `UserDefaults`.
- Esquema versionado (`VersionedSchema`) desde la primera versión que se use de verdad.

## Hardware y protocolos (lo aprendido; no lo rompas)

- Kickr Core 2 — FTMS `0x1826`: datos `0x2AD2`, control point `0x2AD9` (`0x00` pedir control, `0x05` ERG, `0x11` SIM con pendiente en 0,01 %), estado `0x2ADA`. Si otra app tiene el control, el `0x00` se rechaza: muéstralo claro.
- Zwift Click V2 — servicio `0xFC82`; handshake `RideOn` en sync RX; botones con opcode `0x23` (protobuf, campo 1 = ButtonMap, **bit a 0 = pulsado**); batería opcode `0x19` (campo 2 = %).
- El Click **izquierdo reenvía los botones del derecho**: con los dos conectados, cada pulsación del derecho llega dos veces (30–150 ms). `ZwiftButtonAggregator` asigna un mando «dueño» por botón e ignora ecos durante 0,4 s. Mantén sus tests.
- El izquierdo puede bloquearse para apps que no son Zwift: reconexión automática silenciosa y, como respaldo, todas las funciones críticas también en el derecho.
- Pulsómetro: servicio estándar `0x180D`, medida `0x2A37`.
- **No copies código** de BikeControl (licencia no comercial) ni de Auuki (AGPL): solo se leen como referencia de protocolo.
- Sin Bluetooth en el simulador de iOS: las pruebas con hardware se hacen en el Mac («My Mac»).

## Cómo trabajamos

| Comando | Qué hace |
|---|---|
| `make test` | Tests de `SommetKit` (sin hardware). |
| `make build` | Compila la app de Mac. |
| `make build-ios` | Comprueba que compila para iPhone/iPad. |
| `make run` | Regenera el proyecto, compila y abre la app de Mac. |
| `make demo` | Abre la app en modo demo (dispositivos simulados). |
| `make logs` | Logs en vivo del subsistema `app.sommet`. |
| `make lint` | Formato y avisos (swift-format). |

Por cada hito del plan:

1. Lee el hito en `docs/plan-implementacion.md` y escribe un plan corto antes de tocar código.
2. Rama `fase-N/hito-corto` (p. ej. `f2/migrar-kit`).
3. Primero los tests de la lógica nueva, luego la implementación. `make test` y `make build` en verde; `make build-ios` también si tocaste algo compartido.
4. Si el hito necesita hardware, termina con una **lista de comprobación para el usuario** (qué abrir, qué hacer, qué debería ver) y lee después los logs con `log show`.
5. Commits pequeños en español («Añade parser de la banda de pecho»). Marca el hito como hecho en el plan y apunta cualquier decisión nueva en `docs/decisiones.md` con fecha.
6. No empieces la fase siguiente sin que se cumpla el criterio de cierre de la actual.

Si algo del plan resulta imposible o mala idea al implementarlo, **para y explícalo** en vez de improvisar otra arquitectura.
