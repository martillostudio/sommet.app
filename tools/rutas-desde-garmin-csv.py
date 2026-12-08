"""Rutas aproximadas a partir del CSV de actividades de Garmin Connect (el que exporta la lista).

Ese CSV no trae el trazado, solo el resumen de cada salida. Esto:
  1. Agrupa las salidas al aire libre que parecen la misma ruta (mismo sitio, distancia, desnivel
     y altitud máxima parecidos) y se queda con la mejor de cada grupo: más NP y, si no hay
     potencia, más velocidad media.
  2. Para cada una inventa un perfil con su distancia, su desnivel y sus altitudes mínima y máxima
     (subida hasta la máxima, ondulaciones y bajada) y lo escribe como GPX marcado
     `<type>sommet:aproximada</type>`: SOMMET lo rueda pero no lo manda al mapa del .fit.

Uso: python3 -I tools/rutas-desde-garmin-csv.py Activities.csv carpeta-de-salida
Solo biblioteca estándar. No sale nada a la red.
"""

import csv
import math
import os
import random
import sys

PASO = 10.0
DISTINTA_DISTANCIA = 0.12  # 12 %
DISTINTO_DESNIVEL = 0.20  # 20 %
DISTINTA_ALTURA = 60.0  # metros de altitud máxima
MINIMO_KM = 15.0
META = "Ciclismo en sala"
MESES = "ene feb mar abr may jun jul ago sep oct nov dic".split()


def numero(s):
    s = (s or "").replace(",", "").replace("'", "").strip()
    try:
        return float(s)
    except ValueError:
        return None


def lugar(titulo):
    for corte in (" Ciclismo", " - "):
        if corte in titulo:
            return titulo.split(corte)[0]
    return titulo


def generico(titulo):
    return " Ciclismo " in titulo


def salidas(ruta_csv):
    with open(ruta_csv, encoding="utf-8-sig") as f:
        filas = list(csv.DictReader(f))
    lista = []
    for r in filas:
        if r["Tipo de actividad"] == META:
            continue
        d, a = numero(r["Distancia"]), numero(r["Ascenso total"])
        hmin, hmax = numero(r["Altura mínima"]), numero(r["Altura máxima"])
        if not d or d < MINIMO_KM or a is None or hmax is None:
            continue
        titulo = r["Título"].strip()
        lista.append(
            dict(
                fecha=r["Fecha"][:10], titulo=titulo, lugar=lugar(titulo), km=d, desnivel=a,
                hmin=max(hmin or 0.0, 0.0), hmax=hmax, np=numero(r["Normalized Power® (NP®)"]),
                velocidad=numero(r["Velocidad media"]) or 0.0,
            )
        )
    return lista


def misma_zona(x, y):
    zona = lambda s: "Barcelona" if s in ("Forat del vent", "Tibidabo", "Barcelona") else s
    return zona(x["lugar"]) == zona(y["lugar"])


def parecidas(x, y):
    return (
        misma_zona(x, y)
        and abs(x["km"] - y["km"]) / max(x["km"], y["km"]) < DISTINTA_DISTANCIA
        and abs(x["desnivel"] - y["desnivel"]) / max(x["desnivel"], y["desnivel"], 1) < DISTINTO_DESNIVEL
        and abs(x["hmax"] - y["hmax"]) < DISTINTA_ALTURA
    )


def mejor(grupo):
    return max(grupo, key=lambda s: (s["np"] or 0, s["velocidad"]))


def agrupar(lista):
    grupos = []
    for s in sorted(lista, key=lambda s: s["fecha"], reverse=True):
        for g in grupos:
            if all(parecidas(s, o) for o in g):
                g.append(s)
                break
        else:
            grupos.append([s])
    return grupos


# MARK: Perfil


def media(v, n):
    m = n // 2
    return [sum(v[max(0, i - m) : i + m + 1]) / len(v[max(0, i - m) : i + m + 1]) for i in range(len(v))]


def desnivel(alt):
    s = media(alt, int(50 / PASO))
    return sum(max(b - a, 0) for a, b in zip(s, s[1:]))


def suave(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def perfil(s, semilla):
    n = int(s["km"] * 1000 / PASO) + 1
    h0, cima = s["hmin"], s["hmax"]
    cima = min(cima, h0 + s["desnivel"])  # sin desnivel para llegar, la cima baja
    rnd = random.Random(semilla)
    subida_fin = rnd.uniform(0.30, 0.45)
    bajada_ini = subida_fin + rnd.uniform(0.08, 0.2)
    ondas = [(rnd.uniform(3000, 9000), rnd.uniform(0, 2 * math.pi), rnd.uniform(0.5, 1.0)) for _ in range(4)]

    def altitudes(amplitud):
        alt = []
        for i in range(n):
            x = i / (n - 1)
            base = h0 + (cima - h0) * (suave((x - 0.04) / (subida_fin - 0.04)) - suave((x - bajada_ini) / (0.96 - bajada_ini)))
            onda = sum(p * math.sin(2 * math.pi * i * PASO / l + f) for l, f, p in ondas) / 2
            envolvente = math.sin(math.pi * x)  # sin ondas en la salida y la llegada
            alt.append(min(max(base + amplitud * onda * envolvente, h0), cima))
        return media(alt, int(200 / PASO))

    lo, hi = 0.0, 600.0
    for _ in range(40):
        a = (lo + hi) / 2
        if desnivel(altitudes(a)) < s["desnivel"]:
            lo = a
        else:
            hi = a
    return altitudes((lo + hi) / 2)


def maxima(alt):
    p = media(alt, int(200 / PASO))
    k = int(100 / PASO)
    return max(((p[i + k] - p[i]) / 100 * 100 for i in range(len(p) - k)), default=0)


def gpx(nombre, descripcion, alt):
    # Coordenadas de relleno (hacia el norte desde 0, 0): solo dan la distancia; la ruta va marcada
    # como aproximada y SOMMET no las usa para el mapa.
    grados = PASO / 6_371_008.8 * 180 / math.pi
    filas = "\n".join(
        f'      <trkpt lat="{i * grados:.7f}" lon="0.0000000"><ele>{e:.1f}</ele></trkpt>' for i, e in enumerate(alt)
    )
    escapar = lambda t: t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="SOMMET tools/rutas-desde-garmin-csv.py" xmlns="http://www.topografix.com/GPX/1/1">
  <trk>
    <name>{escapar(nombre)}</name>
    <desc>{escapar(descripcion)}</desc>
    <type>sommet:aproximada</type>
    <trkseg>
{filas}
    </trkseg>
  </trk>
</gpx>
"""


def fecha_corta(f):
    a, m, d = f.split("-")
    return f"{int(d)}-{MESES[int(m) - 1]}-{a}"


def main(ruta_csv, salida):
    os.makedirs(salida, exist_ok=True)
    grupos = agrupar(salidas(ruta_csv))
    grupos.sort(key=lambda g: (-len(g), -mejor(g)["km"]))
    for g in grupos:
        b = mejor(g)
        con_nombre = None if generico(b["titulo"]) else b["titulo"]
        km = f"{b['km']:.0f}".replace(".", ",")
        nombre = con_nombre or f"{b['lugar']} · {km} km +{b['desnivel']:.0f} m"
        veces = f" · {len(g)} salidas" if len(g) > 1 else ""
        rendimiento = f"{b['np']:.0f} W NP" if b["np"] else f"{b['velocidad']:.1f} km/h".replace(".", ",")
        desc = f"Aproximada · mejor: {fecha_corta(b['fecha'])}, {rendimiento}{veces}"
        alt = perfil(b, b["fecha"])
        archivo = os.path.join(salida, f"garmin-{b['fecha']}.gpx")
        with open(archivo, "w", encoding="utf-8") as f:
            f.write(gpx(nombre, desc, alt))
        print(
            f"{len(g):2d}× {nombre[:44]:44s} {b['km']:5.1f} km +{b['desnivel']:5.0f} m (perfil +{desnivel(alt):5.0f} m,"
            f" {min(alt):4.0f}–{max(alt):4.0f} m, máx. {maxima(alt):4.1f} %)"
        )
    print(f"{len(grupos)} rutas en {salida}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Uso: python3 -I tools/rutas-desde-garmin-csv.py Activities.csv carpeta-de-salida")
    main(sys.argv[1], sys.argv[2])
