# Licencias de terceros

| Qué | Versión | Licencia | Dónde | Notas |
|---|---|---|---|---|
| Geist Sans (Regular, Medium) | 1.9.2 | SIL Open Font License 1.1 | `Packages/SommetKit/Sources/SommetDesign/Fuentes/` | © The Geist Project Authors (vercel/geist-font). Sin «Reserved Font Name». |
| Geist Mono (Regular, Medium) | 1.9.2 | SIL Open Font License 1.1 | ídem | ídem |
| Geist Pixel Square | 1.9.2 | SIL Open Font License 1.1 | ídem | ídem; va en el mismo paquete y bajo el mismo `OFL.txt`. |

La OFL permite incluir las fuentes en una app (también GPL) siempre que el texto de la licencia vaya con ellas (`Fuentes/OFL-Geist.txt`, que se copia dentro de la app) y que las fuentes no se vendan por separado. Solo se incluyen los cinco pesos que usa el manual.

## Descartado

| Qué | Por qué |
|---|---|
| `garmin/fit-swift-sdk` (FIT SDK de Garmin) | Su licencia («FIT Protocol License Agreement») solo permite uso interno, no permite distribuirlo ni sublicenciarlo, y prohíbe (§2.d) distribuirlo bajo una licencia que obligue a publicar el código fuente, como la GPL-3.0 de SOMMET. El `.fit` lo escribe un codificador propio (`SommetFIT`), hecho a partir del formato público; el CRC (CRC-16/ARC) se calcula a partir de su polinomio. |
