#!/usr/bin/env python3
"""Genera los perfiles de los puertos precargados de SOMMET (F5.2).

Para cada puerto de tools/puertos.json:
  1. Trazado: la carretera de OpenStreetMap entre el inicio y la cima, con el enrutador de
     routing.openstreetmap.de (perfil de coche: solo carreteras, sin atajos por pista).
  2. Relieve: la altitud de cada punto, cada 10 m, del modelo Copernicus GLO-30 (teselas COG de
     1° × 1° en el registro de datos abiertos de AWS), con interpolación bilineal.
  3. Escribe App/Resources/Puertos/<id>.gpx, que la app lee como cualquier GPX (Ruta).

Solo biblioteca estándar. Las teselas se guardan en build/dem/ para no bajarlas otra vez.
Nada de Strava, Komoot ni webs de puertos. Uso: make puertos  (o  python3 tools/generar-puertos.py [id…])
"""

import json
import math
import os
import struct
import subprocess
import sys
import urllib.parse
import zlib
from xml.sax.saxutils import escape, quoteattr

UA = "SOMMET-tools/1.0 (generador de perfiles de puertos)"
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG = os.path.join(RAIZ, "tools", "puertos.json")
SALIDA = os.path.join(RAIZ, "App", "Resources", "Puertos")
CACHE = os.path.join(RAIZ, "build", "dem")
ENRUTADOR = "https://routing.openstreetmap.de/routed-car/route/v1/driving/{}?overview=full&geometries=geojson"
DEM = "https://copernicus-dem-30m.s3.amazonaws.com/{0}/{0}.tif"
PASO = 10.0
SUAVIZADO = 250  # metros de media sobre la altitud del modelo
RADIO_TIERRA = 6_371_008.8

ATRIBUCION = (
    "Trazado: © OpenStreetMap contributors (ODbL). "
    "Relieve: Copernicus DEM GLO-30, © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 "
    "provided under COPERNICUS by the European Union and ESA; all rights reserved."
)


def descargar(url):
    # Con curl y no con urllib: el Python del sistema en macOS trae un LibreSSL viejo que no
    # negocia TLS con algunos servidores.
    r = subprocess.run(
        ["curl", "-sSfL", "--retry", "3", "--max-time", "300", "-A", UA, url], capture_output=True, check=False
    )
    if r.returncode != 0:
        raise SystemExit(f"No se pudo bajar {url}: {r.stderr.decode().strip()}")
    return r.stdout


# MARK: Trazado


def trazado(puerto):
    """Puntos (lat, lon) de la carretera del inicio a la cima, pasando por «via»."""
    paradas = [puerto["inicio"], *puerto.get("via", []), puerto["cima"]]
    coordenadas = ";".join(f"{lon},{lat}" for lat, lon in paradas)
    datos = json.loads(descargar(ENRUTADOR.format(urllib.parse.quote(coordenadas, safe=",;."))))
    if datos.get("code") != "Ok" or not datos.get("routes"):
        raise SystemExit(f"{puerto['id']}: el enrutador no encuentra camino ({datos.get('code')}).")
    return [(lat, lon) for lon, lat in datos["routes"][0]["geometry"]["coordinates"]]


def metros(a, b):
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 2 * RADIO_TIERRA * math.asin(math.sqrt(h))


def remuestrear(puntos, paso):
    """Un punto cada `paso` metros por el camino (y el último)."""
    salida = [puntos[0]]
    falta = paso
    for a, b in zip(puntos, puntos[1:]):
        tramo = metros(a, b)
        recorrido = 0.0
        while tramo - recorrido >= falta:
            recorrido += falta
            f = recorrido / tramo
            salida.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
            falta = paso
        falta -= tramo - recorrido
    if salida[-1] != puntos[-1]:
        salida.append(puntos[-1])
    return salida


# MARK: Relieve (GeoTIFF de Copernicus)


class Tesela:
    """Una tesela COG de Copernicus GLO-30: TIFF clásico, float32, en bloques DEFLATE."""

    def __init__(self, datos):
        self.datos = datos
        orden = datos[:2]
        if orden == b"II":
            self.e = "<"
        elif orden == b"MM":
            self.e = ">"
        else:
            raise ValueError("no es un TIFF")
        magia, ifd = struct.unpack(self.e + "HI", datos[2:8])
        if magia != 42:
            raise ValueError("BigTIFF no soportado")
        etiquetas = self._ifd(ifd)
        self.ancho = etiquetas[256][0]
        self.alto = etiquetas[257][0]
        self.ancho_bloque = etiquetas[322][0]
        self.alto_bloque = etiquetas[323][0]
        self.desplazamientos = etiquetas[324]
        self.tamanos = etiquetas[325]
        self.compresion = etiquetas.get(259, [1])[0]
        self.predictor = etiquetas.get(317, [1])[0]
        if etiquetas.get(258, [32])[0] != 32 or etiquetas.get(339, [3])[0] != 3:
            raise ValueError("se esperaba float32")
        escala = etiquetas[33550]
        punto = etiquetas[33922]
        self.paso_x, self.paso_y = escala[0], escala[1]
        self.x0 = punto[3] - punto[0] * self.paso_x
        self.y0 = punto[4] + punto[1] * self.paso_y
        # GeoKey 1025 (GTRasterTypeGeoKey): 1 = el valor es del área del píxel, 2 = de su esquina.
        claves = etiquetas.get(34735, [])
        area = True
        for i in range(4, len(claves), 4):
            if claves[i] == 1025:
                area = claves[i + 3] == 1
        self.centro = 0.5 if area else 0.0
        self.bloques_por_fila = math.ceil(self.ancho / self.ancho_bloque)
        self.cache = {}

    def _ifd(self, desplazamiento):
        tamanos = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 11: 4, 12: 8, 16: 8}
        formatos = {1: "B", 2: "c", 3: "H", 4: "I", 11: "f", 12: "d", 16: "Q"}
        (n,) = struct.unpack(self.e + "H", self.datos[desplazamiento : desplazamiento + 2])
        etiquetas = {}
        for k in range(n):
            base = desplazamiento + 2 + 12 * k
            etiqueta, tipo, cuenta = struct.unpack(self.e + "HHI", self.datos[base : base + 8])
            if tipo not in formatos:
                continue
            largo = tamanos[tipo] * cuenta
            if largo <= 4:
                crudo = self.datos[base + 8 : base + 8 + largo]
            else:
                (donde,) = struct.unpack(self.e + "I", self.datos[base + 8 : base + 12])
                crudo = self.datos[donde : donde + largo]
            etiquetas[etiqueta] = list(struct.unpack(self.e + formatos[tipo] * cuenta, crudo))
        return etiquetas

    def _bloque(self, indice):
        if indice in self.cache:
            return self.cache[indice]
        inicio = self.desplazamientos[indice]
        crudo = self.datos[inicio : inicio + self.tamanos[indice]]
        if self.compresion in (8, 32946):
            crudo = zlib.decompress(crudo)
        elif self.compresion != 1:
            raise ValueError(f"compresión {self.compresion} no soportada")
        n = self.ancho_bloque
        if self.predictor == 3:
            # Predictor de coma flotante (nota técnica 3 de TIFF): bytes por planos y diferencias.
            fila = 4 * n
            salida = bytearray(len(crudo))
            for f in range(self.alto_bloque):
                b = bytearray(crudo[f * fila : (f + 1) * fila])
                for i in range(1, fila):
                    b[i] = (b[i] + b[i - 1]) & 0xFF
                for k in range(n):
                    salida[f * fila + 4 * k : f * fila + 4 * k + 4] = bytes((b[k], b[n + k], b[2 * n + k], b[3 * n + k]))
            valores = struct.unpack(f">{n * self.alto_bloque}f", bytes(salida))
        elif self.predictor == 1:
            valores = struct.unpack(f"{self.e}{n * self.alto_bloque}f", crudo)
        else:
            raise ValueError(f"predictor {self.predictor} no soportado")
        self.cache[indice] = valores
        return valores

    def _pixel(self, i, j):
        i = min(max(i, 0), self.ancho - 1)
        j = min(max(j, 0), self.alto - 1)
        bloque = (j // self.alto_bloque) * self.bloques_por_fila + i // self.ancho_bloque
        v = self._bloque(bloque)[(j % self.alto_bloque) * self.ancho_bloque + i % self.ancho_bloque]
        if v < -1000:
            raise ValueError("sin dato de altitud en el modelo")
        return v

    def altitud(self, lat, lon):
        fx = (lon - self.x0) / self.paso_x - self.centro
        fy = (self.y0 - lat) / self.paso_y - self.centro
        i, j = math.floor(fx), math.floor(fy)
        dx, dy = fx - i, fy - j
        arriba = self._pixel(i, j) * (1 - dx) + self._pixel(i + 1, j) * dx
        abajo = self._pixel(i, j + 1) * (1 - dx) + self._pixel(i + 1, j + 1) * dx
        return arriba * (1 - dy) + abajo * dy


TESELAS = {}


def tesela(lat, lon):
    la, lo = math.floor(lat), math.floor(lon)
    nombre = "Copernicus_DSM_COG_10_{}{:02d}_00_{}{:03d}_00_DEM".format(
        "N" if la >= 0 else "S", abs(la), "E" if lo >= 0 else "W", abs(lo)
    )
    if nombre not in TESELAS:
        ruta = os.path.join(CACHE, nombre + ".tif")
        if not os.path.exists(ruta):
            os.makedirs(CACHE, exist_ok=True)
            print(f"  Bajando {nombre}…", flush=True)
            datos = descargar(DEM.format(nombre))
            with open(ruta + ".parcial", "wb") as f:
                f.write(datos)
            os.replace(ruta + ".parcial", ruta)
        with open(ruta, "rb") as f:
            TESELAS[nombre] = Tesela(f.read())
    return TESELAS[nombre]


# MARK: Resumen y GPX


def media(valores, ventana_puntos):
    mitad = ventana_puntos // 2
    salida = []
    for i in range(len(valores)):
        trozo = valores[max(0, i - mitad) : i + mitad + 1]
        salida.append(sum(trozo) / len(trozo))
    return salida


def resumen(puntos, altitudes):
    distancia = sum(metros(a, b) for a, b in zip(puntos, puntos[1:]))
    suave = media(altitudes, int(50 / PASO))
    desnivel = sum(max(b - a, 0) for a, b in zip(suave, suave[1:]))
    pendiente = media(altitudes, int(200 / PASO))
    salto = int(100 / PASO)
    maxima = max(
        ((pendiente[i + salto] - pendiente[i]) / (salto * PASO) * 100 for i in range(len(pendiente) - salto)),
        default=0,
    )
    media_total = (altitudes[-1] - altitudes[0]) / distancia * 100 if distancia else 0
    return distancia, desnivel, media_total, maxima


def gpx(puerto, puntos, altitudes):
    filas = "\n".join(
        f'      <trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele></trkpt>'
        for (lat, lon), ele in zip(puntos, altitudes)
    )
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<!-- Generado por tools/generar-puertos.py. {escape(ATRIBUCION)} -->
<gpx version="1.1" creator="SOMMET tools/generar-puertos.py" xmlns="http://www.topografix.com/GPX/1/1">
  <metadata>
    <name>{escape(puerto["nombre"])}</name>
    <desc>{escape(puerto["vertiente"])}</desc>
    <copyright author={quoteattr(ATRIBUCION)}/>
  </metadata>
  <trk>
    <name>{escape(puerto["nombre"])}</name>
    <desc>{escape(puerto["vertiente"])}</desc>
    <trkseg>
{filas}
    </trkseg>
  </trk>
</gpx>
"""


def main(ids):
    with open(CONFIG, encoding="utf-8") as f:
        puertos = json.load(f)["puertos"]
    if ids:
        puertos = [p for p in puertos if p["id"] in ids]
    os.makedirs(SALIDA, exist_ok=True)
    for p in puertos:
        print(f"{p['nombre']} {p['vertiente']}", flush=True)
        puntos = remuestrear(trazado(p), PASO)
        # El modelo de 30 m mide árboles y paredes de desfiladero junto a la carretera: rampas falsas de
        # 50–100 m al 16–27 %. Una media de 250 m las quita y deja las de verdad (Angliru, máx. ~22 %).
        crudas = [tesela(lat, lon).altitud(lat, lon) for lat, lon in puntos]
        altitudes = media(crudas, int(SUAVIZADO / PASO))
        with open(os.path.join(SALIDA, p["id"] + ".gpx"), "w", encoding="utf-8") as f:
            f.write(gpx(p, puntos, altitudes))
        distancia, desnivel, media_total, maxima = resumen(puntos, altitudes)
        print(
            f"  {distancia / 1000:.2f} km · {altitudes[0]:.0f} → {altitudes[-1]:.0f} m · +{desnivel:.0f} m"
            f" · media {media_total:.1f} % · máx. (100 m) {maxima:.1f} %"
        )


if __name__ == "__main__":
    main(sys.argv[1:])
