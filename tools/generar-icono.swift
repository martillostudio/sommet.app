#!/usr/bin/env swift
// Genera el icono de SOMMET (AppIcon.appiconset) a partir del manual de marca:
// el perfil de etapa en barras, negro sobre papel, con un solo píxel cuadrado de señal
// en la cima («ESTÁS AQUÍ»). Sin degradados, sin círculos.
//
//   make icono   (o: swift tools/generar-icono.swift App/Resources/Assets.xcassets/AppIcon.appiconset)
//
// iOS/iPadOS: un PNG de 1024 a sangre (el sistema recorta las esquinas), con variantes
// oscura y tintada. macOS: la plantilla de Big Sur (placa redondeada de 824 sobre 1024,
// con sombra) en todos los tamaños.

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Colores del manual (se repiten aquí porque es un script fuera de la app).
struct Tinta {
    let fondo: CGColor
    let barras: CGColor
    let senal: CGColor
}

func color(_ hex: UInt32, _ alfa: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alfa)
}

let dia = Tinta(fondo: color(0xFFFFFF), barras: color(0x141414), senal: color(0xBF5129))  // Teja
let noche = Tinta(fondo: color(0x0F0F0E), barras: color(0xE8E7E3), senal: color(0xDB6A40))
// Tintada (iOS 18+): el sistema colorea una imagen en grises sobre fondo transparente.
let tintada = Tinta(fondo: color(0x000000, 0), barras: color(0xFFFFFF), senal: color(0xA8A8A5))

/// Dibuja el motivo en un cuadrado de `lado` puntos con origen abajo a la izquierda.
func dibujarMotivo(_ ctx: CGContext, lado: CGFloat, tinta: Tinta) {
    // Retícula de 1024: 9 barras de 56 con huecos de 16, base a 264 del borde inferior.
    let u = lado / 1024
    let ancho: CGFloat = 56, hueco: CGFloat = 16
    let alturas: [CGFloat] = [120, 176, 152, 232, 304, 280, 376, 440, 248]
    let cima = alturas.firstIndex(of: alturas.max()!)!
    let total = CGFloat(alturas.count) * ancho + CGFloat(alturas.count - 1) * hueco
    let x0 = (1024 - total) / 2
    let base: CGFloat = 264

    ctx.setFillColor(tinta.barras)
    for (i, h) in alturas.enumerated() {
        let x = x0 + CGFloat(i) * (ancho + hueco)
        ctx.fill(CGRect(x: x * u, y: base * u, width: ancho * u, height: h * u))
    }
    // La señal: un píxel cuadrado encima de la cima, separado por un hueco.
    ctx.setFillColor(tinta.senal)
    let xc = x0 + CGFloat(cima) * (ancho + hueco)
    ctx.fill(CGRect(x: xc * u, y: (base + alturas[cima] + hueco) * u, width: ancho * u, height: ancho * u))
}

func lienzo(_ px: Int) -> CGContext {
    CGContext(
        data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

/// iOS: cuadrado a sangre.
func iconoIOS(_ px: Int, tinta: Tinta) -> CGImage {
    let ctx = lienzo(px)
    let lado = CGFloat(px)
    ctx.setFillColor(tinta.fondo)
    ctx.fill(CGRect(x: 0, y: 0, width: lado, height: lado))
    dibujarMotivo(ctx, lado: lado, tinta: tinta)
    return ctx.makeImage()!
}

/// macOS: placa redondeada de 824/1024 centrada, con sombra suave y filete.
func iconoMac(_ px: Int) -> CGImage {
    let ctx = lienzo(px)
    let u = CGFloat(px) / 1024
    let placa = CGRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let forma = CGPath(roundedRect: placa, cornerWidth: 185 * u, cornerHeight: 185 * u, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * u), blur: 20 * u, color: color(0x000000, 0.3))
    ctx.addPath(forma)
    ctx.setFillColor(dia.fondo)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(forma)
    ctx.clip()
    ctx.translateBy(x: placa.minX, y: placa.minY)
    dibujarMotivo(ctx, lado: placa.width, tinta: dia)
    ctx.restoreGState()

    // Filete del manual para que la placa blanca no se pierda sobre fondos claros.
    ctx.addPath(forma)
    ctx.setStrokeColor(color(0xD9D9D6))
    ctx.setLineWidth(max(2 * u, 0.5))
    ctx.strokePath()
    return ctx.makeImage()!
}

func guardar(_ imagen: CGImage, _ url: URL) {
    let destino = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destino, imagen, nil)
    guard CGImageDestinationFinalize(destino) else { fatalError("No se pudo escribir \(url.path)") }
}

// MARK: Salida

let argumentos = CommandLine.arguments
let carpeta = URL(
    fileURLWithPath: argumentos.count > 1 ? argumentos[1] : "App/Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)

var imagenes: [[String: Any]] = []

guardar(iconoIOS(1024, tinta: dia), carpeta.appending(path: "ios.png"))
guardar(iconoIOS(1024, tinta: noche), carpeta.appending(path: "ios-noche.png"))
guardar(iconoIOS(1024, tinta: tintada), carpeta.appending(path: "ios-tintada.png"))
imagenes.append(["filename": "ios.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"])
imagenes.append([
    "appearances": [["appearance": "luminosity", "value": "dark"]],
    "filename": "ios-noche.png", "idiom": "universal", "platform": "ios", "size": "1024x1024",
])
imagenes.append([
    "appearances": [["appearance": "luminosity", "value": "tinted"]],
    "filename": "ios-tintada.png", "idiom": "universal", "platform": "ios", "size": "1024x1024",
])

for punto in [16, 32, 128, 256, 512] {
    for escala in [1, 2] {
        let nombre = "mac-\(punto)@\(escala)x.png"
        guardar(iconoMac(punto * escala), carpeta.appending(path: nombre))
        imagenes.append(["filename": nombre, "idiom": "mac", "scale": "\(escala)x", "size": "\(punto)x\(punto)"])
    }
}

let contenido: [String: Any] = ["images": imagenes, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contenido, options: [.prettyPrinted, .sortedKeys])
try json.write(to: carpeta.appending(path: "Contents.json"))

let catalogo = carpeta.deletingLastPathComponent().appending(path: "Contents.json")
if !FileManager.default.fileExists(atPath: catalogo.path) {
    try Data(#"{ "info" : { "author" : "xcode", "version" : 1 } }"#.utf8).write(to: catalogo)
}
print("Icono generado en \(carpeta.path)")
