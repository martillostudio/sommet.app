# Pruebas pendientes

Lo que falta probar a mano para cerrar la **Fase 2** (y lo adelantado de la Fase 3). Cada prueba dice qué hacer, qué deberías ver y qué pasarle a Claude Code. Marca `[x]` al hacerla.

**Antes de empezar**

- Instala la versión de prueba: `make instalar` (queda en `/Applications/Sommet.app`; ábrela desde Launchpad o Spotlight como cualquier app). Usa los mismos datos que `make run`.
- Para mirar el log mientras pruebas: `make logs` en una terminal.
- Si algo falla: copia lo que salga en `make logs` (o `make capturas`, en las pruebas de captura) y pásalo.

---

## Sin rodillo (se puede hacer ya)

### 1. Primera configuración · F2.7
- [ ] Abre la app. Debe salir la **primera configuración** (si ya la hiciste, `defaults delete app.sommet.Sommet primeraConfiguracionHecha` y vuelve a abrirla).
- [ ] Perfil: escribe el peso con coma («70,5»). Prueba un **FTP de 900**: debe salir un aviso que dice qué hacer. Pon tu FTP real y sigue.
- [ ] Bici: elige el desarrollo de la Grizl (**Shimano GRX 1×12 · 40 · 10-51**) y llámala como quieras.
- [ ] Dispositivos: «Empezar a usar SOMMET» sin emparejar nada.
- [ ] Cierra y abre la app: no vuelve a salir la primera configuración y **Ajustes → Perfil** tiene lo que escribiste.
- Pásame: si el cassette de la Grizl es de verdad el **10-51** (si no, cuál).

### 2. Navegación y tema · F2.7
- [ ] Recorre **Hoy, Entrenar, Plan, Historial y Ajustes** por la barra lateral.
- [ ] Ajustes → Apariencia → **Noche**: toda la app cambia al momento (fondo casi negro, nunca negro puro). Vuelve a **Automático**.
- [ ] Ajustes → Apariencia → Color de la señal → **Hielo**: la barra de «ESTÁS AQUÍ» pasa a azul.

### 3. Modo demo y mandos con el teclado · F2.3, F2.4, F2.7
- [ ] Ajustes → Modo demo → activa **Dispositivos simulados**. Arriba sale «DEMO» y los cuatro aparatos.
- [ ] Haz clic en la ventana y pulsa `A`, `+`, `-` y las flechas. En `make logs`: «Botón: A → Pausa», «Botón: marcha+ dcha → Marcha más dura»… **una sola vez** cada una.
- [ ] Pulsa `X` (bloquea el Click izquierdo simulado). Unos 20–25 s después, en el log: «lleva N s sin noticias: lo reconecto». Pulsa una flecha: llega.
- [ ] Ajustes → Dispositivos → Registro de los mandos: aparece la reconexión silenciosa. Prueba «Copiar registro».
- [ ] Hoy → **Empezar**: se abre la ventana de rodaje con potencia, cadencia y pulso en vivo.
- [ ] Desactiva el modo demo al terminar.

### 4. Vista minimizada · F2.8
- [ ] Con el modo demo activado, en la ventana de rodaje → **Ventana flotante**: ventana pequeña con el entreno de ejemplo avanzando.
- [ ] Pon otra app a pantalla completa (p. ej. YouTube en Safari): la ventana flotante **sigue encima**.
- [ ] Prueba también **Barra fina**.
- Pásame: cuál te gusta más (la elección definitiva, mejor después de rodar con ellas).

### 5. Entrenos e importar .zwo · F3.5
- [ ] Entrenar: biblioteca por tipos con perfil, duración y TSS. Abre uno: detalle con explicación y tramos.
- [ ] **Importar .zwo**: elige uno exportado de Zwift, MyWhoosh o intervals.icu. Aparece en «Importados».

### 6. Importar de taylor-zwift
- [ ] En la terminal: `make exportar-taylor` (deja `SOMMET-desde-taylor` en el Escritorio).
- [ ] Ajustes → **Importar de taylor-zwift** → «Elegir carpeta…» → `SOMMET-desde-taylor`. Sale una tabla con el TSS de SOMMET y el de taylor-zwift de cada actividad (deben coincidir).
- [ ] Si quieres, «Usar este perfil» (FTP, peso, FC máx. y desarrollo de taylor-zwift).
- [ ] Historial: tus 9 actividades. Abre una: métricas, perfil de potencia, mejores potencias y zonas.
- [ ] Importa otra vez: «9 ya estaban», sin duplicados.

### 7. Subir a intervals.icu · F3.9, F3.10
- [ ] Importa a mano en intervals.icu y en Garmin Connect uno de los `.fit` de `~/Desktop/SOMMET-fit` (`make exportar-fit` si no está): debe entrar sin errores, con potencia, pulso, cadencia y la vuelta.
- [ ] Ajustes → Subir sesiones → pega tu clave de intervals.icu → «Guardar y comprobar»: «Conectado como …».
- [ ] Historial → abre una sesión importada que **no** estuviera en intervals.icu → «Subir a intervals.icu». En unos segundos: «Subida · i…» y aparece en intervals.icu.
- [ ] Sin wifi, prueba con otra: queda «en cola» con el motivo; al volver la red se sube sola (como mucho, en 5 min).

### 7b. El plan en intervals.icu y en el Edge · F4.5
- [ ] Ajustes → Subir sesiones → activa «Plan al calendario». En unos segundos: «Próximos 7 días en intervals.icu: N sesiones».
- [ ] En el calendario de intervals.icu, esos días tienen los entrenos del plan (con su gráfico) **una sola vez**: los que había puesto taylor-zwift en esos días ya no están; lo que pusiste a mano sigue.
- [ ] En intervals.icu → Settings → Garmin, activa «Upload planned workouts» si no lo está; en Garmin Connect → Calendario aparece el de hoy; sincroniza el Edge y búscalo en Entrenamientos.
- Pásame: si algo sale repetido o falta, y el nombre de la sesión que no cuadre.

### 8. Banda de pecho · F2.2
- [ ] Moja bien los electrodos y póntela. Desconéctala del reloj y del móvil si los tienes cerca.
- [ ] `make captura` 1 minuto y luego `make capturas`. En `build/capturas.txt` deberían salir líneas `CAPTURA ← 2A37 … [16 …]` con «→ 72 ppm · contacto true».
- Pásame: `build/capturas.txt` (o dime que está y lo leo).

---

## Con el rodillo

### Marchas virtuales · F3.3
- [ ] Ajustes → Bici: el desarrollo de la Grizl. Ajustes → Marchas virtuales: **Pendiente** y el piñón que tenga el rodillo (14 por defecto; mira cuántos dientes tiene el Zwift Cog).
- [ ] Hoy → rodaje libre → Empezar. Arriba: «Marcha 9/12 · 40×16». Pedalea a 90 rpm.
- [ ] **+** endurece y **−** suaviza, una marcha por pulsación y sin tirones; en `make logs` cada cambio manda «SIM …».
- [ ] Con 2 platos (otro desarrollo), asigna «Cambiar de plato» a un botón en Ajustes → Botones y pruébalo.
- [ ] Repite 10 min con **Vatios** (ERG): + y − cambian los vatios; deja de pedalear y vuelve a empezar.
- Pásame: cuál se siente más como tu bici, si 200 W en llano te da unos 30–34 km/h y cuántos dientes tiene el piñón del rodillo.

### Rodaje libre · F3.7
- [ ] Rodaje libre → **Pendiente** 3 %: se nota la cuesta; Y y Z la cambian medio punto (arriba lo pone).
- [ ] **Vatios** 150 W: el rodillo los mantiene aunque cambies de cadencia; + y − cambian 10 W, Y y Z 5 W.
- [ ] **Zona de potencia** Z2: rueda dentro y no sale nada; aprieta fuerte unos 20 s y sale «Por encima de Z2…»; se va al volver.
- [ ] **Zona de pulso** Z2 (necesita la FC máxima en el perfil): pasados 2', si subes por encima de la zona 1' sale el aviso.
- [ ] Rodando en **Zona de potencia**, sube la pendiente con Y y cambia arriba a **Pendiente**: sigue la misma cuesta, sin parar. Cambia a **Vatios**: pasa a ERG al 65 % del FTP. Al volver a abrir un rodaje libre sale el último modo.
- Pásame: si algún aviso llega tarde o molesta, y si los pasos (0,5 %, 10 W, 5 W) se quedan cortos o largos.

### Rutas y puertos en SIM · F5.1, F5.2
- [ ] Entrenar tiene pestañas arriba (Entrenos · Rutas · Tests · Libre) y recuerda la última. En Rutas: «Clásicas» deja solo los puertos, «Mías» los GPX importados; «Dureza» pone el Stelvio arriba y el botón lo da la vuelta.
- [ ] Entrenar → Rutas → Clásicas: salen seis (Alpe d'Huez, Angliru, Lagos de Covadonga, Mont Ventoux, Stelvio, Tourmalet) con su distancia, media y perfil.
- [ ] Entrenar → Puertos → **Angliru** → Rodar: el perfil sale con «ESTÁS AQUÍ» al principio y arriba la pendiente de ahora.
- [ ] Rueda unos minutos: la distancia y «Queda» avanzan, la señal se mueve en el perfil y la cuesta se nota cuando sube la pendiente.
- [ ] La velocidad es la de la bici virtual: subiendo al 10 % con 200 W, unos 8–9 km/h, aunque el rodillo gire más rápido.
- [ ] + y − cambian de marcha; Y y Z no tocan la pendiente.
- [ ] Una ruta GPX tuya (Rutas → Rodar) igual. Al terminarla, «Ruta completada» y suena el fin una vez.
- [ ] Guárdala: en intervals.icu sale como actividad virtual **con el mapa** de la ruta y su altitud.
- Pásame: si la velocidad o la cuesta se sienten raras (demasiado dura o blanda) y si la inercia (unos 4 s) es mucha o poca.

### Plan de SOMMET · F4.4 (sin rodillo)
- [ ] Plan: con el invierno sale «Después» con la fecha en que termina. Pulsa «Pasar ya al plan de SOMMET»: semana 1 de Base, sesiones de lunes a viernes, y si el lunes ya pasó sin hacerla, «Ajustes de esta semana» dice adónde se movió.
- [ ] Hoy enseña la sesión del motor y, si una regla la cambió, el porqué arriba.
- [ ] «Volver al plan de invierno»: todo como antes. Con «Plan al calendario» activado, intervals.icu cambia esos días en ambos sentidos sin duplicar.
- [ ] Prepara una sesión dura (p. ej. SS 2×20') y contesta «Cansado»: sale la propuesta de Z2 60'. «Hacer Z2 60'» empieza el Z2; «Seguir con lo previsto», el entreno elegido; con un Z2, «Cansado» empieza sin preguntar.
- Pásame: si el reparto de la semana o algún texto de los ajustes no te convence.

### Tu primer entreno con SOMMET · F3.4, F3.6, F3.8
Recomendado: empieza por **Recuperación activa 30'** (suave) y, si va bien, un entreno de series.
- [ ] Empareja el Kickr, los Click y la banda (Ajustes → Dispositivos) y cierra Zwift y MyWhoosh.
- [ ] Entrenar → abre el entreno → **Empezar** → «¿Cómo vienes?» → pedalea.
- [ ] El rodillo sigue los vatios del entreno; en los cambios de bloque, sube o baja en unos 3 s **sin tirón**. Oyes 3-2-1 antes de cada cambio.
- [ ] Con los mandos: **A** pausa y sigue; **B** salta al siguiente intervalo; **+/−** cambian la intensidad (se ve «105 %»).
- [ ] Deja de pedalear 5 s: «En pausa · pedalea para seguir»; vuelve a pedalear y sigue solo.
- [ ] Al acabar, **Terminar** → resumen → esfuerzo → **Guardar**. Aparece en Historial y, con la clave de intervals.icu puesta, se sube sola.
- Pásame: si hubo tirones, si algo no respondió y el log (`make logs`) si falló algo.

### El entreno del plan · plan de invierno, avisos de F3.6
- [ ] Con SOMMET cerrada: `make traer-taylor` (clave de intervals.icu y semana del plan). Ajustes → Conexiones dice «conectado».
- [ ] Hoy enseña el entreno del día (viernes 11-dic: **Test de rampa**, semana 4) con vatios y cadencia de cada tramo; Plan marca la semana 4.
- [ ] **Empezar** → rueda. Bajo la cadencia se lee «Pide 85–95 rpm» y en «Siguiente» la cadencia del próximo tramo.
- [ ] Baja la cadencia por debajo de 85 rpm 15 s: aparece «Cadencia baja…» y se va al volver a 85–95.
- [ ] Si no llegas a los vatios (p. ej. a 60 rpm) 20 s: «No llegas…»; con el pulso ≥ 95 % de tu FC máx.: alerta.
- [ ] Al guardar, la sesión aparece en intervals.icu sola.
- Pásame: si algún aviso molestó o llegó tarde, y `make logs` (cada aviso queda en el log).

## Con el rodillo · cierra la Fase 2

Se puede hacer todo en una tarde: primero la captura (5 min), luego el rodaje de prueba con el Kickr y por último los 30 min de los Click.

### 9. Captura de bytes reales · F2.1, F2.2
- [ ] Enciende el Kickr, despierta los dos Click y ponte la banda. Cierra Zwift y MyWhoosh.
- [ ] `make captura` y pedalea suave **unos 3 minutos**. La app cambia sola: llano → **ERG 120 W** (30 s) → **SIM 3 %** (60 s) → **SIM −2 %** (90 s) → llano (120 s). Debes notar cada cambio.
- [ ] Mientras tanto, pulsa **todos los botones** de los dos mandos, uno a uno, alguno dos veces seguidas.
- [ ] Cierra la app y `make capturas`: «N mensajes en build/capturas.txt» (cientos).
- [ ] Opcional: abre Zwift, deja que coja el rodillo y repite `make captura` (para capturar «otra app tiene el control»).
- Pásame: dime que está `build/capturas.txt`.

### 10. Reconexión del Kickr · F2.3
- [ ] En la app (sin modo demo): Ajustes → Dispositivos → **Buscar dispositivos** y empareja el Kickr, los dos Click y la banda.
- [ ] Hoy → Empezar. Pedalea. **Apaga el Kickr** (desenchúfalo) y vuelve a encenderlo.
- [ ] Debe volver solo en **menos de 10 s** (arriba, el icono del rodillo vuelve a negro; en el log «Rodillo disponible»).
- [ ] Con Zwift abierto y controlando el rodillo, la app debe decir: «Cierra Zwift o MyWhoosh: el rodillo ya tiene otra app al mando».

### 11. Click izquierdo, 30 minutos · F2.4
- [ ] **a)** Sin abrir Zwift antes: 30 min con SOMMET abierto, pulsando algún botón de vez en cuando (mejor pedaleando). Al acabar, Ajustes → Dispositivos → **Copiar registro** y pégamelo.
- [ ] **b)** Abre Zwift, conecta los Click, ciérralo. En SOMMET, **Borrar** el registro y repite los 30 min. Copia el registro otra vez.
- Pásame: los dos registros.

### 12. Elegir la vista minimizada · F2.8
- [ ] Rueda un rato con cada una (Mac: flotante y barra; iPad si lo pruebas: imagen en imagen y barra).
- Pásame: la elegida.

---

## Lo que no hace falta probar todavía

Entrenar de verdad con SOMMET (ERG por bloques, marchas, guardar la sesión, subir a intervals.icu) llega en la Fase 3 cuando la Fase 2 esté cerrada.
