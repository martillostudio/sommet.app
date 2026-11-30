#if os(iOS)
    import AVFoundation
    import AVKit
    import CoreMedia
    import SwiftUI
    import UIKit
    import os

    /// Imagen en imagen (iPad/iPhone): convierte `MiniRodaje` en un «vídeo» en directo, un fotograma
    /// por segundo, con `AVSampleBufferDisplayLayer` y `AVPictureInPictureController`.
    @MainActor
    final class ImagenEnImagen: NSObject {
        let capa = AVSampleBufferDisplayLayer()
        private var controlador: AVPictureInPictureController?
        private var tic: Task<Void, Never>?
        private let log = Logger(subsystem: "app.sommet", category: "app")

        var disponible: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

        override init() {
            super.init()
            capa.videoGravity = .resizeAspect
        }

        /// Empieza a pintar `contenido` en la capa y abre la imagen en imagen.
        func empezar(contenido: @escaping @MainActor () -> AnyView) {
            guard disponible else {
                log.error("Imagen en imagen no disponible en este dispositivo")
                return
            }
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            if controlador == nil {
                let fuente = AVPictureInPictureController.ContentSource(
                    sampleBufferDisplayLayer: capa, playbackDelegate: self)
                controlador = AVPictureInPictureController(contentSource: fuente)
                controlador?.requiresLinearPlayback = true
            }
            tic?.cancel()
            tic = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    self?.pintar(contenido())
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            // Deja que llegue el primer fotograma antes de abrirla.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(400))
                self?.controlador?.startPictureInPicture()
            }
        }

        func parar() {
            controlador?.stopPictureInPicture()
            tic?.cancel()
            tic = nil
        }

        private func pintar(_ vista: AnyView) {
            let renderer = ImageRenderer(content: vista)
            renderer.scale = 2
            guard let imagen = renderer.cgImage, let muestra = Self.muestra(de: imagen) else { return }
            if capa.status == .failed { capa.flush() }
            capa.enqueue(muestra)
        }

        private static func muestra(de imagen: CGImage) -> CMSampleBuffer? {
            var pixeles: CVPixelBuffer?
            let atributos = [
                kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            ]
            guard
                CVPixelBufferCreate(
                    kCFAllocatorDefault, imagen.width, imagen.height, kCVPixelFormatType_32BGRA,
                    atributos as CFDictionary, &pixeles) == kCVReturnSuccess,
                let pixeles
            else { return nil }
            CVPixelBufferLockBaseAddress(pixeles, [])
            defer { CVPixelBufferUnlockBaseAddress(pixeles, []) }
            guard
                let contexto = CGContext(
                    data: CVPixelBufferGetBaseAddress(pixeles), width: imagen.width, height: imagen.height,
                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixeles),
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return nil }
            contexto.draw(imagen, in: CGRect(x: 0, y: 0, width: imagen.width, height: imagen.height))

            var formato: CMVideoFormatDescription?
            CMVideoFormatDescriptionCreateForImageBuffer(
                allocator: kCFAllocatorDefault, imageBuffer: pixeles, formatDescriptionOut: &formato)
            guard let formato else { return nil }
            var tiempo = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: 1),
                presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
            var muestra: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(
                allocator: kCFAllocatorDefault, imageBuffer: pixeles, formatDescription: formato,
                sampleTiming: &tiempo, sampleBufferOut: &muestra)
            if let muestra, let adjuntos = CMSampleBufferGetSampleAttachmentsArray(muestra, createIfNecessary: true) {
                let dict = unsafeBitCast(CFArrayGetValueAtIndex(adjuntos, 0), to: CFMutableDictionary.self)
                CFDictionarySetValue(
                    dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                    Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
            }
            return muestra
        }
    }

    extension ImagenEnImagen: AVPictureInPictureSampleBufferPlaybackDelegate {
        nonisolated func pictureInPictureController(
            _ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool
        ) {}

        nonisolated func pictureInPictureControllerTimeRangeForPlayback(
            _ pictureInPictureController: AVPictureInPictureController
        ) -> CMTimeRange {
            // En directo: sin principio ni fin.
            CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
        }

        nonisolated func pictureInPictureControllerIsPlaybackPaused(
            _ pictureInPictureController: AVPictureInPictureController
        ) -> Bool { false }

        nonisolated func pictureInPictureController(
            _ pictureInPictureController: AVPictureInPictureController,
            didTransitionToRenderSize newRenderSize: CMVideoDimensions
        ) {}

        nonisolated func pictureInPictureController(
            _ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime,
            completion completionHandler: @escaping @Sendable () -> Void
        ) { completionHandler() }
    }

    /// Muestra la capa de vídeo (tiene que estar en pantalla para que funcione la imagen en imagen).
    struct VistaCapa: UIViewRepresentable {
        let capa: AVSampleBufferDisplayLayer

        func makeUIView(context: Context) -> UIView {
            let vista = Contenedor()
            vista.capa = capa
            vista.layer.addSublayer(capa)
            return vista
        }

        func updateUIView(_ uiView: UIView, context: Context) {}

        private final class Contenedor: UIView {
            var capa: AVSampleBufferDisplayLayer?
            override func layoutSubviews() {
                super.layoutSubviews()
                capa?.frame = bounds
            }
        }
    }
#endif
