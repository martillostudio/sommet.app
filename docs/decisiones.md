# Registro de decisiones

| Fecha | Decisión |
|---|---|
| 2026-11-23 | SOMMET se replantea desde cero como **entrenador de rodillo**, no simulador. Fuera 3D, avatares y multijugador. |
| 2026-11-23 | Público: para mí ahora, construida «lista para cualquiera» (sin cuentas ni servidor). |
| 2026-11-23 | Nativa de Apple (Swift 6 + SwiftUI). Web descartada: Safari en iOS/iPadOS no tiene Web Bluetooth. |
| 2026-11-23 | Modo rodaje para **Mac e iPad por igual**; iPhone para consulta y rodaje compacto. |
| 2026-11-23 | El **plan vive dentro de la app** (generado por fases, carga calculada en la app). intervals.icu solo recibe las sesiones. |
| 2026-11-23 | Datos en SwiftData + iCloud; la app funciona sin red. |
| 2026-11-23 | Repo nuevo `martillostudio/sommet.app`. `taylor-zwift` queda como laboratorio; su Bluetooth se migra como `SommetKit` en la Fase 2. |
| 2026-11-23 | Cuestionario: mínimo 3 días/semana, sesiones de ~1 h o más; prioridad no lesionarse; objetivo forma y salidas más largas sin fecha; FTP ~185 W. |
| 2026-11-23 | Plan **adaptativo**; las salidas exteriores (Garmin vía intervals.icu) cuentan en la carga y reajustan el plan. |
| 2026-11-23 | Pulsómetro de banda Bluetooth. Sesiones: ERG, rutas SIM, fuerza/baja cadencia y rodaje libre con propósito. |
| 2026-11-23 | Vista minimizada para ver series: se prueban ventana flotante (Mac), PiP (iPad) y barra fina, y se decide probando. |
| 2026-11-23 | Avisos sonoros/voz desactivables, perfil restante, comparar con sesiones anteriores. Paisaje/vídeo de ruta, más adelante. |
| 2026-11-23 | En ERG, +/− ajustan la intensidad ±5 %. Mapeo de mandos: +/− marchas, A pausa, B saltar, Y/Z dato, cruceta menús. |
| 2026-11-23 | Sin cuenta Apple de pago por ahora: Mac como plataforma principal y sin sincronizar; iCloud preparado para activarse. |
| 2026-11-23 | Licencia GPL-3.0. Diseño de pantallas en el lienzo de diseño de Claude. |
| 2026-11-23 | Tras el MVP, primero el plan adaptativo. Días fijos: lunes a viernes rodillo, fines de semana salidas en exterior que cuentan en la carga. |
| 2026-11-23 | Enviar entrenos estructurados al Garmin Edge. Montaje variable: el modo rodaje se adapta a cualquier tamaño. App en español. |
| 2026-11-23 | Notificaciones: recordatorio del entreno del día y resumen semanal. |
| 2026-11-23 | Motor del plan con reglas legibles que explican cada cambio; sensaciones antes de la sesión y esfuerzo percibido (1–10) al terminar. |
| 2026-11-23 | Exportación completa en formatos abiertos (.fit por sesión + archivo con todo). |
| 2026-11-23 | **intervals.icu es el puente:** SOMMET sube sesiones (.fit) y copia el plan a su calendario por API (clave personal); intervals.icu envía los entrenos de la semana a Garmin Connect y de ahí al Edge. |
| 2026-11-23 | Strava no se integra directamente: su API exige suscripción de pago desde el 1-jun-2026. |
| 2026-11-23 | Garmin Connect: la API personal es solo lectura; SOMMET exporta el .fit para importarlo a mano. |
| 2026-11-23 | Puertos precargados: perfiles generados con OpenStreetMap (ODbL, con atribución) + relieve Copernicus GLO-30. Fase 5. |
| 2026-11-23 | Marca SOMMET: sin conflicto evidente en una búsqueda rápida; registro formal (EUIPO/OEPM) antes de publicar. |
| 2026-11-23 | **Conectores Strava y Garmin**, intercambiables. Al terminar una sesión: si Strava está conectado se sube allí (prioridad); si no, a Garmin; si ninguno sube, se ofrece el .fit para importarlo a mano. intervals.icu siempre recibe la sesión. Límites actuales: la API de Strava exige suscripción de pago del desarrollador; la API personal de Garmin solo lee. El conector se activa cuando haya vía. |
| 2026-11-24 | **Avisos durante el entreno** (propuesta): pulso por encima de zona en fondo (60 s), no llegar al objetivo en ERG (20 s <90 %), pasarse de potencia con zona, cadencia fuera de rango, pulso muy alto (≥95 % FC máx, no silenciable), deriva de pulso, sensor perdido, cambio de intervalo. Tres niveles (información, aviso, alerta); uno a la vez; se van solos al volver a zona; sin repetir en 2 min; mantener Y silencia 10 min; sonido y voz desactivables; el tiempo fuera de zona va al resumen y al plan. |
| 2026-11-30 | Stack confirmado: Swift 6 + SwiftUI nativo. Revisadas web pura (sin Web Bluetooth en Safari de iPad/iPhone), Tauri (plugin de Bluetooth poco usado) y Flutter (reescribir lo que ya funciona): ninguna compensa. Plan de implementación por hitos en `plan-implementacion.md` e instrucciones para Claude Code en `CLAUDE.md`. La Fase 2 puede empezar en paralelo con el diseño. |
| 2026-11-30 | F2.0: el `.xcodeproj` **no se versiona**; se genera siempre desde `project.yml` (`make project`, y en la CI). Un único target `Sommet` multiplataforma (macOS nativo + iOS/iPadOS), bundle id `app.sommet.Sommet`. |
| 2026-11-30 | F2.0: firma en el Mac «Sign to Run Locally» (sin cuenta de pago) con App Sandbox + Bluetooth; la CI compila sin firmar. Para el iPhone/iPad hace falta poner un Team ID en `project.yml`. |
| 2026-11-30 | F2.0: `fit-swift-sdk` aún no se añade; `SommetFIT` queda vacío hasta el hito que exporte el .fit. Tests con Swift Testing. Un test vigila la regla de oro (SommetKit no importa CoreBluetooth, SwiftUI, SwiftData, UIKit ni AppKit). Los `Logger` se crean con `Registro.logger(_:)` (subsistema `app.sommet`, una categoría por módulo). |
| 2026-11-30 | F2.0: la CI usa el Xcode estable más reciente del runner `macos-latest` y comprueba formato con `swift-format lint --strict`. |
| 2026-11-30 | F2.1: de `CicloBluetooth` **no se migra el `BluetoothHub` entero** (mezcla modo demo, modo puente de MyWhoosh y estado de UI, y en F2.3 lo sustituye `DeviceHub`). Se migra la capa CoreBluetooth como `BluetoothCentral` (solo mueve bytes y avisa con eventos) y lo que decidía el hub pasa a `SommetKit` con tests: `FTMSController` (pedir control, objetivo pendiente, recuperar tras reconectar, «otra app tiene el control») y `DeviceKind` (clasificar por servicio o nombre). El parser del pulsómetro queda para F2.2. Nombres de tipos en inglés, como los de CLAUDE.md (`ZwiftButtonAggregator`, `TrainerDevice`); comentarios y textos en español. |
| 2026-11-30 | F2.1: los bytes reales del 19-nov **no se conservan** (el log del sistema ya los borró; en `taylor-zwift` solo quedan la batería `19 10 64`, el `0xFF` y el mapa `0xFFFFFFEE`). Se añade el **modo captura** (`make captura` / `make capturas`): conecta rodillo y Click, recorre SIM → ERG 120 W → SIM 3 % → SIM −2 % → llano y apunta cada mensaje en bruto. Las capturas nuevas sustituyen a las del 19-nov en el criterio de cierre de F2.1. |
| 2026-11-30 | F2.3: `DeviceHub` vive en **SommetKit** (no importa CoreBluetooth: trabaja con los protocolos `TrainerDevice`, `HeartRateDevice`, `ControllerDevice` y un `DeviceProvider`), así que el estado, la reconexión (1, 2, 4, 8, 10 s), los avisos de control, el pulso de respaldo del rodillo y el filtro de ecos de los Click se prueban con dispositivos falsos y reloj manual. Las implementaciones reales (`BluetoothDeviceProvider`) y las simuladas (`SimDeviceProvider`) están en SommetBluetooth, como dice CLAUDE.md; el ciclista simulado (`DemoRider`, de `taylor-zwift`) en SommetKit. |
| 2026-11-30 | F2.3: el `Clock` de CLAUDE.md se llama `AppClock` (`SystemClock` y `ManualClock`) para no chocar con `Swift.Clock`. |
| 2026-11-30 | F2.3: los dispositivos recordados se guardan provisionalmente como JSON en las preferencias (`UserDefaultsDeviceMemory`, no son secretos) detrás del protocolo `DeviceMemory`; en F2.6 pasan a SwiftData (`DispositivoRecordado`). El modo demo arranca con los cuatro simulados ya emparejados; el teclado hace de mandos (+ − A B Y Z y flechas) y el Click izquierdo simulado reenvía lo del derecho, como el real. Activarlo desde Ajustes llega con F2.7. |
| 2026-11-30 | F2.3: un rodillo «sin control» sigue recibiendo los objetivos: así vuelve a pedir el control y se recupera solo cuando el usuario cierra la otra app. |
| 2026-11-30 | F2.6: modelos SwiftData dentro de `EsquemaV1` (`VersionedSchema`) con `PlanMigracion`; nombres en español como en el plan (`Perfil`, `Bici`, `Desarrollo`, `DispositivoRecordado`, `Entreno`, `Sesion`, `SubidaSesion`, `SemanaPlan`, `SesionPlanificada`, `SalidaExterior`). Reglas CloudKit vigiladas por `EsquemaTests`. Enumerados como texto; los bloques de un entreno como JSON en un solo atributo; el estado de subida por conector como modelo aparte (`SubidaSesion`) con reintentos e id remoto. iCloud apagado (`cloudKitDatabase: .none`) hasta tener cuenta de pago. |
| 2026-11-30 | F2.6: primera configuración = perfil con FTP 185 W, peso 75 kg y zonas por defecto (potencia 55/75/90/105/120/150 % FTP; pulso 60/70/80/90 % FC máx) + bici «Carretera» con Shimano 2×12 50/34 11-34. El GRX 1×12 40 · 10-51 (Grizl) es uno de los desarrollos predefinidos que se pueden elegir; **cassette de la Grizl por confirmar**. El modo demo y el modo captura usan un almacén en memoria para no tocar los datos de verdad. Los dispositivos recordados pasan a SwiftData (`SwiftDataDeviceMemory`) y se retira el almacén provisional de F2.3. |

## Pendiente (cierra la Fase 0)

- [ ] Strava: decidir si se paga la suscripción (≈12 $/mes) para activar la subida automática.
- [ ] Antes de publicar: consultar SOMMET en el registro de marcas (EUIPO/OEPM).
