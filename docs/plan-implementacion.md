# SOMMET — Plan de implementación por fases

> Para Claude Code. Cada **hito** (F2.1, F2.2…) es una unidad de trabajo: una sesión de Claude Code, una rama y un PR. Las reglas generales están en `CLAUDE.md`. Este documento dice **qué** construir, **en qué orden** y **cómo se sabe que está hecho**.
>
> Estado de partida (30-nov-2026): Fases 0 (definición) cerrada y 1 (diseño) en curso en el lienzo «SOMMET — App». En el repo de laboratorio `taylor-zwift` ya funcionan con hardware el Kickr (datos, SIM, ERG) y los dos Click V2 (botones, ecos, batería).

## Cómo usar este plan

**Bucle de cada hito**

```
leer hito → plan corto → tests → código → make test/build → (prueba con hardware del usuario) → logs → arreglos → PR → marcar ✅
```

**Mensaje para empezar un hito en Claude Code** (copiar y cambiar el número):

```
Lee CLAUDE.md y docs/plan-implementacion.md. Vamos con el hito F2.3.
Antes de escribir código, dame un plan de 5–10 pasos y dime qué tendré que probar yo con el rodillo.
```

**Leyenda:** 🧪 se prueba con tests automáticos · 🚲 necesita al usuario con hardware · 🎨 necesita diseño aprobado en el lienzo · ⛔ bloqueante para la fase siguiente.

**Paralelismo con el diseño.** La Fase 2 no depende de las pantallas (la marca ya está cerrada), así que puede empezar ya mientras sigue la Fase 1. Lo marcado 🎨 espera a que la pantalla correspondiente esté aprobada; mientras tanto se puede hacer con la versión más sobria posible.

---

## Fase 2 — Cimientos

**Objetivo:** proyecto nuevo y limpio, lógica migrada, dispositivos conectando de forma fiable, componentes de marca y esqueleto navegable.

**Criterio de cierre ⛔:** la app abre en Mac (y compila para iPad); conecta rodillo, los dos mandos y la banda de pecho, y se reconecta sola; el Click izquierdo aguanta 30 min usable; `make test` en verde y la CI pasa.

### F2.0 Proyecto y herramientas
- `project.yml` (XcodeGen) con un target de app multiplataforma (macOS + iOS/iPadOS), bundle id `app.sommet.Sommet`, entitlements (App Sandbox + Bluetooth en macOS), `NSBluetoothAlwaysUsageDescription` en español.
- Paquete local `Packages/SommetKit` con los seis módulos vacíos y sus targets de tests.
- `Makefile` con `test`, `build`, `build-ios`, `run`, `demo`, `logs`, `lint` (que use el Xcode de `/Applications` aunque `xcode-select` apunte a las Command Line Tools, como en `taylor-zwift`).
- CI en GitHub Actions (runner de macOS): `swift test` del paquete y `xcodebuild build` para macOS e iOS en cada push. Repo público → minutos gratis.
- `.gitignore`, `README.md` breve, `docs/decisiones.md` con las decisiones ya tomadas.
- **Hecho cuando:** `make run` abre una ventana vacía «SOMMET» y la CI está en verde. 🧪

### F2.1 Migrar la lógica de `taylor-zwift`
- Llevar de `CicloKit` a `SommetKit`: parser de Indoor Bike Data, comandos del control point, parser del Click V2 (handshake, ButtonMap, batería) y `ZwiftButtonAggregator`, **con sus tests**.
- Llevar de `CicloBluetooth` a `SommetBluetooth` la capa CoreBluetooth que ya funciona.
- Repasar nombres y concurrencia para Swift 6 estricto (actores o `@MainActor` donde toque, tipos `Sendable`).
- Nada de UI antigua: las pantallas de `taylor-zwift` no se migran.
- **Hecho cuando:** todos los tests migrados pasan y hay al menos un test por tipo de mensaje con bytes reales capturados el 19-nov. 🧪

### F2.2 Pulsómetro
- Parser de Heart Rate Measurement `0x2A37` (formato de 8 y 16 bits, RR opcionales, contacto del sensor) en `SommetKit`; conexión en `SommetBluetooth`.
- **Hecho cuando:** tests con tramas de ejemplo y la banda de pecho muestra pulsaciones en el log. 🧪 🚲

### F2.3 Gestor de dispositivos y reconexión
- `DeviceHub` (`@Observable`): escaneo por servicio, emparejamiento, **dispositivos recordados** (identificador de CoreBluetooth + nombre), conexión automática al abrir la app, estado por dispositivo (buscando, conectando, conectado, sin control, desconectado) y batería.
- Reconexión automática con espera creciente (1, 2, 4… hasta 10 s) para todos los dispositivos. Durante una sesión, perder el rodillo pausa la sesión; recuperarlo la reanuda y vuelve a mandar el último objetivo (ERG o pendiente).
- Detección de «otra app tiene el control» (respuesta del control point al `0x00`) con mensaje claro.
- **Dispositivos simulados** (`SimTrainer`, `SimHeartRate`, `SimController`) que generan datos creíbles (potencia que sigue el objetivo ERG con algo de ruido, cadencia 85–95, FC que sube con la potencia) y botones desde el teclado (+/−, A, B, Y, Z, flechas). Se activan con `make demo` o desde Ajustes.
- **Hecho cuando:** tests del estado y la reconexión con reloj inyectado; con hardware, apagar y encender el Kickr a mitad de rodaje y que vuelva solo en menos de 10 s. 🧪 🚲

### F2.4 Prueba larga del Click izquierdo ⛔
- Registro con hora de cada pulsación, conexión y desconexión de cada mando, exportable como texto.
- Vigilante del izquierdo: si deja de responder (sin notificaciones ni batería en N s), reconexión silenciosa en segundo plano; medir cuánto tarda y si se pierden pulsaciones.
- Respaldo: mapeo alternativo con todas las funciones críticas en el derecho, activable en Ajustes.
- **Prueba del usuario:** 30 min seguidos pulsando de vez en cuando, (a) sin abrir Zwift antes y (b) tras «desbloquear» con Zwift. Anotar en `docs/decisiones.md` qué pasó y si hace falta suscripción de Zwift. 🚲

### F2.5 Sistema de diseño (`SommetDesign`)
- Fuentes Geist Sans, Geist Mono y Geist Pixel Square incluidas en la app (comprobar la licencia de cada una antes de empaquetarla y apuntarla en `docs/`).
- Tokens: colores de día y de noche, señales por estación (calculada por fecha, con opción de fijarla en Ajustes), espaciados de la retícula, radios, grosores de filete.
- Estilos de texto: `cifraProtagonista` (Pixel), `dato` y `etiqueta` (Mono mayúsculas), `texto` y `titulo` (Sans 400/500). Formateadores con coma decimal, espacio antes de la unidad y cifras tabulares.
- Componentes: `CifraProtagonista`, `DatoMono` (etiqueta + valor + unidad), `PerfilEtapa` (barras con «ESTÁS AQUÍ», coloreables por zona o por pendiente), `PixelAhora`, `OProgreso` (la O que se completa, 320 ms ease-out), `Filete`, `Tarjeta`, botones primario/secundario, `EstadoDispositivo` (icono + batería), set inicial de iconos del capítulo 05.
- Pantalla oculta «Galería» con todos los componentes en día y noche (sirve de catálogo y de revisión visual).
- **Hecho cuando:** la galería se ve igual que el manual en Mac y en iPad, en los dos modos. Tests de los formateadores. 🧪 🎨

### F2.6 Modelo de datos (`SommetData`)
- Modelos SwiftData (compatibles con CloudKit, ver `CLAUDE.md`): `Perfil` (peso, altura, FTP, FC máx y en reposo, zonas), `Bici` y `Desarrollo` (platos, piñones, rueda), `DispositivoRecordado`, `Entreno` (bloques), `Sesion` (resumen, sensaciones, esfuerzo 1–10, archivo de muestras, estado de subida por conector), `SemanaPlan` / `SesionPlanificada` (vacíos hasta la Fase 4), `SalidaExterior` (vacío hasta la Fase 4).
- Valores por defecto de la primera configuración: FTP 185 W, 2×12 de carretera (50/34 + 11–34) además de la Grizl 1×12 del usuario como opción. Nada de esto cableado: todo editable.
- `VersionedSchema` v1 y repositorios con funciones claras (`guardar(sesion:)`, `ultimas(n:)`…), probados con un contenedor en memoria.
- **Hecho cuando:** tests de los repositorios en verde. 🧪

### F2.7 Esqueleto de navegación
- Mac: barra lateral con Hoy · Entrenar · Plan · Historial · Ajustes. iPad: barra lateral o pestañas según tamaño. iPhone: pestañas.
- Modo rodaje a pantalla completa (en Mac, dentro de la única ventana de la app; decisión del 6-dic).
- Primera configuración (perfil, bici, emparejar dispositivos) mínima pero funcional.
- Ajustes: dispositivos (de F2.3), perfil, bici, modo demo, tema (auto/día/noche), mapeo de botones.
- Indicador global de dispositivos siempre visible (rodillo, mandos, banda con batería).
- **Hecho cuando:** se navega por todo (pantallas vacías con su título y su cifra de ejemplo) y la primera configuración guarda el perfil. 🎨

### F2.8 Prototipos de vista minimizada
- Tres prototipos con datos simulados: ventana flotante siempre encima (Mac), imagen en imagen (iPad, con `AVPictureInPictureController` y vídeo generado desde una vista) y barra fina.
- **Hecho cuando:** el usuario los prueba rodando y elige; se apunta la decisión. 🚲 🎨

---

## Fase 3 — Rodar (MVP)

**Objetivo:** sustituir a MyWhoosh para entrenar a diario.

**Criterio de cierre ⛔:** dos semanas entrenando solo con SOMMET, cada sesión guardada en la app y subida a intervals.icu sin intervención.

### F3.1 Motor de sesión (`SommetKit`)
- Máquina de estados: preparada → calentando/rodando → en pausa → terminada (y descartada). Pausa manual (botón A), autopausa con potencia y cadencia a 0 durante 3 s (configurable) y reanudación automática al pedalear.
- Muestras a 1 Hz: tiempo, potencia, cadencia, velocidad, distancia, FC, pendiente, marcha, objetivo. Los datos llegan a ritmos distintos: se toma el último valor válido de cada uno en cada segundo.
- Grabación incremental a un archivo por sesión cada pocos segundos; al abrir la app, si hay una sesión a medias, ofrecer recuperarla.
- **Hecho cuando:** tests con trazas sintéticas (pausas, cortes del rodillo, cierre a mitad). 🧪

### F3.2 Métricas
- Medias, máximos, potencia normalizada (media móvil de 30 s, potencia a la cuarta), IF, TSS, kJ, tiempo en zonas de potencia y de FC, mejores potencias (5 s, 1, 5, 20 min).
- **Hecho cuando:** tests con valores calculados a mano y con un archivo real comparado con lo que muestra intervals.icu (tolerancia ±1 %). 🧪

### F3.3 Física y marchas virtuales
- Modelo de potencia ↔ velocidad: masa del ciclista + bici, Crr, CdA, densidad del aire, pendiente. Parámetros con valores típicos de gravel y carretera, editables.
- Desarrollos: 2×12 de carretera por defecto, 1×12 (Grizl), 1×13; el cambio de plato con una pulsación larga o un botón configurable.
- **Mini-spike primero (F3.3a):** comparar dos estrategias en el rodillo y elegir por sensación: (1) modificar la pendiente enviada en SIM según la relación de la marcha frente a una marcha de referencia; (2) calcular la potencia que pediría la velocidad virtual y mandarla en ERG. Apuntar la elección.
- **Hecho cuando:** tests de la física (casos conocidos: 200 W en llano ≈ 32–34 km/h en carretera) y de los saltos de marcha; el usuario dice que «se siente como su bici». 🧪 🚲

### F3.4 Modo ERG
- Objetivo de potencia por bloque; transiciones suaves (rampa de 2–3 s) para no dar un tirón.
- +/− ajustan la intensidad del entreno ±5 % (se muestra como «105 %»); Y/Z cambian el dato secundario.
- Aviso de cadencia baja en ERG (riesgo de «espiral de la muerte»): si la cadencia cae por debajo de 60 rpm, bajar el objetivo temporalmente.
- **Hecho cuando:** tests del cálculo de objetivos; con hardware, un entreno de series se sigue sin tirones. 🧪 🚲

### F3.5 Entrenos
- Formato interno: bloques `constante`, `rampa`, `series` (n × trabajo/descanso), `libre`; cada bloque con duración, % FTP (o rango), cadencia objetivo opcional y texto.
- Importar `.zwo` (los de Zwift/MyWhoosh/TrainerRoad exportados), con tests sobre archivos de ejemplo escritos por nosotros.
- Biblioteca inicial de ~12 entrenos propios, todos ≥ 60 min salvo recuperación: resistencia Z2, tempo, sweet spot, umbral 2×20 y 3×12, VO2max 5×4, fuerza a baja cadencia (50–60 rpm), sprints cortos, recuperación activa.
- **Hecho cuando:** tests del parser y de la expansión de bloques a objetivos por segundo. 🧪

### F3.6 Modo rodaje 🎨
- Según el lienzo aprobado: cifra protagonista (vatios; en ERG el objetivo al lado), datos secundarios en Mono (cadencia, FC, velocidad, tiempo, distancia, marcha, pendiente), perfil del entreno con «ESTÁS AQUÍ» y lo que queda, siguiente intervalo con cuenta atrás.
- Mandos: + / − marchas (o ±5 % en ERG), A pausa, B saltar intervalo, Y/Z dato, cruceta para menús. Mapeo editable en Ajustes.
- Avisos sonoros desactivables: 3-2-1 antes de cada cambio de intervalo y fin de sesión.
- **Avisos durante el entreno** (decisión del 24-nov en `docs/decisiones.md`): motor de avisos en `SommetKit`, probado con tests, con tres niveles (información, aviso, alerta), uno a la vez, que desaparecen al volver a zona y no se repiten en 2 min. Casos: pulso por encima de zona en fondo (60 s), no llegar al objetivo en ERG (20 s por debajo del 90 %), pasarse de potencia con zona, cadencia fuera de rango, pulso muy alto (≥ 95 % de la FC máx, no se puede silenciar), deriva de pulso, sensor perdido y cambio de intervalo. Mantener Y silencia 10 min. El tiempo fuera de zona va al resumen y, en la Fase 4, al plan.
- Se adapta a cualquier tamaño y orientación; la vista minimizada elegida en F2.8.
- **Hecho cuando:** se entrena una sesión completa solo con los mandos, sin tocar el teclado ni la pantalla. 🚲

### F3.7 Rodaje libre
- Tres modos: pendiente fija (SIM con marchas), vatios fijos (ERG) y «mantener zona» (de FC o de vatios) con aviso si te sales.
- **Hecho cuando:** los tres modos funcionan con el rodillo. 🚲

### F3.8 Antes y después
- Antes: «¿Cómo vienes?» con tres opciones (bien · normal · cansado), un toque. Se guarda en la sesión (el plan lo usará en la Fase 4).
- Después: resumen final (tiempo, km, potencia media y normalizada, TSS, kJ, FC media, perfil hecho), esfuerzo 1–10, notas, y guardar · descartar.
- **Hecho cuando:** se guarda la sesión con todo y aparece en Historial (lista simple). 🎨

### F3.9 Exportar `.fit` (`SommetFIT`)
- Codificador propio (el SDK de Garmin no es compatible con la GPL-3.0: ver `decisiones.md`, 30-nov): mensajes file_id, record por segundo, lap por intervalo, session y activity; deporte ciclismo, subdeporte rodillo virtual/indoor.
- **Hecho cuando:** el archivo pasa el validador del FIT SDK y se importa sin errores en intervals.icu y Garmin Connect (importación manual). 🧪 🚲

### F3.10 Conectores de subida (`SommetConnectors`)
- Protocolo `UploadConnector` y **cola de subidas** persistente con reintentos y estado por sesión (pendiente, subida, error con motivo).
- **intervals.icu (siempre):** id de atleta + clave de API personal (en el Llavero), subir el `.fit` al terminar. Verificar los endpoints en la documentación de la API de intervals.icu antes de implementar.
- **Strava** (prioridad si está conectado) y **Garmin**: dejar los conectores definidos y desactivados con el motivo visible en Ajustes (Strava exige suscripción de pago del desarrollador; la API personal de Garmin solo lee). Si ninguno puede subir, botón «Compartir .fit» con la hoja del sistema.
- **Hecho cuando:** tests con un servidor simulado (subida correcta, sin red, clave incorrecta) y una sesión real aparece en intervals.icu sola. 🧪 🚲

---

## Fase 4 — Entrenar con plan

**Objetivo:** que la app decida qué toca cada día, lo explique y se ajuste a lo que haces (también fuera).

**Criterio de cierre ⛔:** un bloque de 4 semanas completo siguiendo el plan desde la app.

### F4.1 Zonas y test de FTP
- Zonas de potencia (7, tipo Coggan) y de FC calculadas desde el perfil.
- Tests: rampa (FTP ≈ 75 % del mejor minuto) y 20 min (FTP ≈ 95 %), con calentamiento guiado. Al terminar, proponer el nuevo FTP y pedir confirmación.
- **Hecho cuando:** tests de los cálculos y un test real hecho en la app. 🧪 🚲

### F4.2 Carga y forma
- Leer las salidas exteriores de intervals.icu (actividades del rango de fechas, con su carga) y guardarlas como `SalidaExterior`.
- CTL (42 días), ATL (7 días) y TSB con medias exponenciales sobre las sesiones de la app y las salidas exteriores.
- **Hecho cuando:** tests con series conocidas; los valores se parecen a los de intervals.icu (mismo orden de magnitud y misma tendencia). 🧪

### F4.3 Motor de plan con reglas legibles
- Plan continuo por bloques (base → umbral → fuerza…), sin fecha objetivo. Semanas de 3–5 sesiones entre lunes y viernes, nunca dos días duros seguidos, ninguna sesión por debajo de ~60 min salvo recuperación, fin de semana libre para salir. Descarga cada 4.ª semana. Subidas de carga semanal limitadas (prioridad: no lesionarse).
- **Reglas como datos**: cada regla tiene condición, acción y texto. Cada cambio queda registrado con su explicación, p. ej. «Bajo la intensidad del lunes: fatiga alta tras 4 h el sábado» o «Cambio las series por Z2: dijiste que venías cansado».
- Reglas mínimas: TSB muy negativo → suavizar; sesión saltada → recolocar o soltar, nunca acumular; salida larga el finde → lunes suave; «cansado» antes de empezar → ofrecer versión suave; esfuerzo 9–10 en una sesión moderada → revisar el FTP; test de FTP cada 4–6 semanas.
- **Hecho cuando:** tests en tabla (situación → plan esperado → explicación) que cubren todas las reglas. 🧪

### F4.4 Pantallas Hoy y Plan 🎨
- Hoy: entreno del día con su perfil, duración y TSS, forma de la semana, estado de dispositivos y «Empezar»; las sensaciones pueden cambiar la sesión antes de empezar (como en la Ronda 1 del lienzo).
- Plan: semanas en calendario de píxeles, bloque actual, carga planificada frente a hecha, y la lista de ajustes con su porqué.
- Entrenar: biblioteca por tipo, rodaje libre y tests.

### F4.5 Plan al Garmin Edge
- Copiar las sesiones de los próximos 7 días al calendario de intervals.icu como entrenos planificados; con «Upload planned workouts» activado allí, llegan a Garmin Connect y al Edge. Actualizar si el plan cambia.
- **Hecho cuando:** el entreno del día aparece en el Edge. 🚲

### F4.6 Avisos
- Notificación local diaria con el entreno de hoy (hora configurable) y resumen semanal el domingo por la tarde.

---

## Fase 5 — Rutas y progreso

**Criterio de cierre ⛔:** rodar en el rodillo una ruta propia de primavera y ver el progreso del invierno.

- **F5.1 Rutas GPX:** importar GPX (Garmin, Komoot, Strava, Wikiloc), suavizar la altitud, calcular la pendiente por tramos y seguirla en SIM según la distancia virtual recorrida. Perfil coloreado por pendiente. 🧪 🚲
- **F5.2 Puertos precargados:** script en `tools/` que genera perfiles propios a partir de OpenStreetMap (trazado) y Copernicus GLO-30 (relieve), guardados como JSON en la app, con la atribución de ambas fuentes en Ajustes. Nada copiado de Strava, Komoot ni webs de puertos. 🧪
- **F5.3 Historial y progreso:** detalle de sesión (potencia, FC, cadencia, zonas, perfil), evolución del FTP, carga y forma, comparar una sesión con otra anterior del mismo entreno o ruta. 🎨
- **F5.4 iPhone pulido:** Hoy, Plan e Historial cómodos en vertical; modo rodaje compacto (cifra + tres datos). 🎨
- **F5.5 Exportación completa:** un archivo con todo (perfil, plan, sesiones en JSON + todos los `.fit`) y su importación. 🧪

---

## Fase 6 — Abrir (opcional)

**Criterio de cierre:** tres personas la usan una semana sin ayuda.

- Apple Developer Program → activar CloudKit (Mac, iPad, iPhone sincronizados), sin caducidad de 7 días en el iPad, TestFlight.
- Primera configuración pulida, textos revisados y preparados para traducir.
- Consultar SOMMET en EUIPO/OEPM; página web del proyecto; política de privacidad (sin servidor: los datos no salen del dispositivo salvo a los servicios que conecte el usuario).
- Si se decide pagar Strava, activar su conector.

---

## Registro de hitos

| Hito | Estado | Notas |
|---|---|---|
| F2.0 Proyecto y herramientas | ✅ | PR #1. CI en verde (tests, formato, macOS e iOS). `.xcodeproj` generado, no versionado. |
| F2.1 Migrar lógica | ⏳ | Lógica y tests migrados. Falta una captura real con `make captura` para los tests de bytes reales. |
| F2.2 Pulsómetro | ⏳ | Parser con tests (8/16 bits, contacto, energía, RR). Falta ver la banda en el log con `make captura`. |
| F2.3 Dispositivos y reconexión | ⏳ | `DeviceHub`, reconexión y simulados con tests; `make demo` conecta todo. Falta la prueba con hardware (apagar y encender el Kickr a mitad de rodaje). La pantalla de emparejar llega con F2.7. |
| F2.4 Prueba larga Click izquierdo | ⏳ | Registro exportable, vigilante con reconexión silenciosa y respaldo en el derecho, con tests y en modo demo. Falta la prueba de 30 min del usuario (a y b). |
| F2.5 Sistema de diseño | ⏳ | Fuentes, tokens, formatos, componentes, iconos y galería con tests. Falta revisar la galería contra el manual (🎨) y verla en iPad. |
| F2.6 Modelo de datos | ✅ | `EsquemaV1`, repositorios y primera configuración con tests en memoria; reglas de CloudKit vigiladas por test. Cassette de la Grizl por confirmar. |
| F2.7 Esqueleto de navegación | ⏳ | Navegación, rodaje, indicador, Ajustes (dispositivos, perfil, bici, botones, tema, demo) y primera configuración que guarda el perfil (con tests). Falta probarlo a mano en Mac e iPad y revisar con el lienzo (🎨). |
| F2.8 Vista minimizada | ⏳ | Prototipos: ventana flotante (Mac), imagen en imagen (iPad/iPhone) y barra fina. Falta que el usuario los pruebe rodando y elija. |
| F3.5 Entrenos | ✅ | Adelantado (ver decisiones 30-nov). Modelo, biblioteca de 23, `.zwo` (leer y escribir), objetivos por segundo, importar en Entrenar. |
| F3.1 Motor de sesión | ✅ | Adelantado. Motor, grabación incremental y recuperación de sesiones a medias, con trazas sintéticas. |
| F3.2 Métricas | ✅ | Adelantado. Tests a mano y `make comparar-taylor`: ±0,4 % frente a intervals.icu en las 3 actividades comparables. |
| F3.9 Exportar .fit | ⏳ | Codificador propio con tests; `make exportar-fit` deja tus actividades en .fit. Falta importarlos a mano en intervals.icu y Garmin Connect. |
| F3.10 Conectores | ⏳ | Cola de subidas y conector de intervals.icu con tests contra servidor simulado. Falta que una sesión real aparezca sola en intervals.icu (clave del usuario). |
| F3.4 Modo ERG | ⏳ | `ControladorERG` con tests. Falta un entreno de series sin tirones con el Kickr. |
| F3.6 Modo rodaje | ⏳ | Sesión de entreno, pantalla, mandos, sonidos, vistas minimizadas reales y motor de avisos (potencia, cadencia por tramo, pulso). Deriva de pulso, banda sin pulso, silenciar 10 min (acción asignable y botón) y tiempo fuera de zona en el resumen, con tests. Falta «mantener Y» para silenciar y rodar con los mandos sin tocar la pantalla (hardware). |
| Plan de invierno (adelanto de F4.4) | ⏳ | Plan de 16 semanas de `taylor-zwift` en Hoy y Plan; `make traer-taylor` trae la clave de intervals.icu y la semana. Falta el primer entreno real del plan. |
| F3.8 Antes y después | ✅ | «¿Cómo vienes?», resumen, perfil hecho, esfuerzo, notas, guardar (con test) y Historial. |
| F3.3 Física y marchas | ⏳ | Modelo físico, marchas virtuales y las dos estrategias de F3.3a (pendiente equivalente y vatios virtuales), elegibles en Ajustes, con tests. +/− cambian de marcha sin vatios fijos. Falta rodar con las dos, elegir una y confirmar el piñón del rodillo. |
| F3.7 Rodaje libre | ⏳ | Pendiente fija, vatios fijos y mantener zona (potencia con media de 10 s, o pulso) con avisos, elegibles al preparar el rodaje o rodando, y recordados, con tests. Falta rodarlos con el Kickr. |
| F4.1 Zonas y test de FTP | ⏳ | Adelantado. Zonas en Ajustes y propuesta de FTP al terminar un test, con tests. Falta un test real hecho en la app. |
| F4.2 Carga y forma | ⏳ | Adelantado. CTL/ATL/TSB idénticos a intervals.icu con `make comparar-taylor`; salidas exteriores de intervals.icu y forma en Hoy, con tests. Falta abrir la app con tu clave y ver que Hoy da lo mismo que intervals.icu. |
| F4.3 Motor de plan | ✅ | Adelantado. Generador de semanas por bloques y 6 reglas como datos, con tests en tabla. Sin conectar a Hoy y Plan (F4.4). |
| F4.4 Hoy y Plan con el motor | ⏳ | `PlanActivo`: manda el invierno y, al acabar (8-mar-2027) o desde el lunes que se elija en Plan, el motor con sus reglas sobre la semana de hoy; Hoy, Plan, avisos y calendario de intervals.icu leen de ahí, con tests. Desde el 20-dic, el plan se pone al día solo (lo atrasado sigue desde hoy, lo adelantado cuenta) y las sesiones se mueven a mano en Plan. Versión sobria sin diseño del lienzo. Falta revisarla (🎨) y vivir el cambio. |
| F4.5 Plan al Garmin Edge | ⏳ | Los próximos 7 días del plan de invierno van al calendario de intervals.icu (con su .zwo) al abrir, cada 6 h y al cambiar el plan, sustituyendo los de SOMMET o taylor-zwift de esos días; interruptor en Ajustes → Subir sesiones; con tests contra servidor simulado. Falta ver el entreno del día en el Edge (🚲). |
| F4.6 Avisos | ⏳ | Aviso diario y resumen del domingo, con tests. Falta activarlos en Ajustes y ver llegar uno. |
| F5.1 Rutas GPX | ⏳ | Importar, suavizar, pendiente por distancia y perfil; se ruedan en SIM (rutas y puertos) con la distancia de la bici virtual y «ESTÁS AQUÍ» en el perfil, con tests. Falta probarlo en el rodillo (🚲). |
| F5.5 Exportación completa | ⏳ | Exportar e importar una carpeta con todo (JSON, muestras y .fit), con tests de ida y vuelta. Falta probarlo a mano en el Mac. |
| F5.3 Historial y progreso | ⏳ | Evolución del FTP, carga y forma de 90 días, pulso y cadencia en el detalle y «frente a la anterior» (mismo entreno, por id desde el esquema V2; rutas por nombre) con eficiencia NP/pulso, con tests; versión sobria sin diseño del lienzo. Falta revisarla (🎨) con tus sesiones. |
| F5.4 iPhone pulido | ⏳ | Hoy, Plan, Historial y detalle cómodos a 390 pt; rodaje compacto (cifra protagonista + pulso y cadencia); fila flexible con tests; capturas estrechas en `make pantallas`. Falta probarlo en un iPhone de verdad (🎨). |
| F5.2 Puertos precargados | ⏳ | `make puertos` genera GPX propios (OSM + Copernicus GLO-30) desde `tools/puertos.json`; sección «Puertos» en Entrenar y atribución en Ajustes, con tests. Hechos: Angliru, Lagos de Covadonga, Tourmalet, Alpe d'Huez, Mont Ventoux y Stelvio (altitud suavizada 250 m para quitar rampas falsas del modelo). Falta la lista del usuario y el Mortirolo (necesita puntos de paso). |
