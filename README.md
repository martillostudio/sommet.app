# SOMMET

Entrenador de rodillo para Mac, iPad e iPhone. Te dice qué toca hoy, controla el Wahoo Kickr mientras lo haces con los Zwift Click V2 en las manos y guarda cada sesión (con copia en intervals.icu).

No es un mundo virtual: nada de 3D, avatares ni multijugador.

**Estado:** Fase 1 (diseño) en curso; Fase 2 (código) en marcha siguiendo [`docs/plan-implementacion.md`](docs/plan-implementacion.md).

El código lo escribe Claude Code siguiendo [`CLAUDE.md`](CLAUDE.md) (stack, arquitectura, marca y forma de trabajar).

| Documento | Qué contiene |
|---|---|
| [producto.md](docs/producto.md) | Visión, para quién es, plataformas y base técnica |
| [funcionalidades.md](docs/funcionalidades.md) | Qué hace la app, por prioridad y fase |
| [pantallas.md](docs/pantallas.md) | Mapa de la app y qué aparece en cada pantalla |
| [datos.md](docs/datos.md) | Qué se guarda, de dónde viene y a dónde sale |
| [fases.md](docs/fases.md) | Plan por fases con criterio de cierre |
| [plan-implementacion.md](docs/plan-implementacion.md) | Hitos de cada fase para Claude Code: tareas, pruebas y criterio de hecho |
| [decisiones.md](docs/decisiones.md) | Registro de decisiones con fecha |
| [pruebas.md](docs/pruebas.md) | Pruebas pendientes a mano (con y sin rodillo) |

El laboratorio de protocolos (Kickr FTMS y Zwift Click V2) está en `martillostudio/taylor-zwift`; su parte de Bluetooth se migrará aquí en la Fase 2.

## Compilar y probar

Necesitas Xcode (en `/Applications`) y [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). El `.xcodeproj` no está en el repo: se genera desde `project.yml`.

| Comando | Qué hace |
|---|---|
| `make test` | Tests de `SommetKit` (sin hardware) |
| `make build` | Compila la app de Mac |
| `make build-ios` | Comprueba que compila para iPhone/iPad |
| `make run` | Regenera el proyecto, compila y abre la app de Mac |
| `make instalar` | Instala la versión final en `/Applications` (para probarla como cualquier app) |
| `make demo` | Abre la app en modo demo (dispositivos simulados) |
| `make logs` | Logs en vivo del subsistema `app.sommet` |
| `make lint` · `make format` | Comprueba o aplica el formato (swift-format) |

Para abrirlo en Xcode: `make project` y abre `Sommet.xcodeproj`. Para instalar en iPhone/iPad, pon tu Team ID en `DEVELOPMENT_TEAM` de `project.yml`.

## Licencia

GPL-3.0 (ver [`LICENSE`](LICENSE)).
