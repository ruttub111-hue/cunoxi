import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Рендер edited-фото для экрана код-пароля: цветокоррекция/фильтры через Core Image,
/// затем геометрия (зум, доворот, поворот на 90°, отражения, сдвиг, fit/fill) в UIKit.
/// Используется и для обоев PosterBoard, и для PNG-клеток клавиатуры TelephonyUI.
enum PasscodePhotoRenderer {
    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    /// Нативное разрешение экрана устройства в пикселях (портрет).
    static func wallpaperSize() -> CGSize {
        let bounds = UIScreen.main.nativeBounds.size
        guard bounds.width > 0, bounds.height > 0 else { return CGSize(width: 1320, height: 2868) }
        return CGSize(width: min(bounds.width, bounds.height), height: max(bounds.width, bounds.height))
    }

    /// Размер холста клавиатуры (сетка 3×4) по разрешению экрана. Таблица якорей
    /// повторяет swiss-knife `computeCanvasSize(for:)`: холст чуть выше, чем шире,
    /// а его пропорции следуют пропорциям экрана.
    static func keypadCanvasSize(forScreen screen: CGSize) -> CGSize {
        let anchors: [(res: CGSize, canvas: CGSize)] = [
            (CGSize(width: 750, height: 1334), CGSize(width: 624, height: 720)),
            (CGSize(width: 828, height: 1792), CGSize(width: 690, height: 812)),
            (CGSize(width: 1080, height: 1920), CGSize(width: 897, height: 1036)),
            (CGSize(width: 1080, height: 2340), CGSize(width: 846, height: 1060)),
            (CGSize(width: 1125, height: 2436), CGSize(width: 882, height: 1104)),
            (CGSize(width: 1170, height: 2532), CGSize(width: 915, height: 1148)),
            (CGSize(width: 1179, height: 2556), CGSize(width: 924, height: 1160)),
            (CGSize(width: 1206, height: 2622), CGSize(width: 939, height: 1192)),
            (CGSize(width: 1242, height: 2688), CGSize(width: 1008, height: 1248)),
            (CGSize(width: 1260, height: 2736), CGSize(width: 987, height: 1268)),
            (CGSize(width: 1284, height: 2778), CGSize(width: 1005, height: 1288)),
            (CGSize(width: 1290, height: 2796), CGSize(width: 1008, height: 1296)),
            (CGSize(width: 1320, height: 2868), CGSize(width: 1032, height: 1328))
        ]
        let safeW = max(240, screen.width)
        let safeH = max(480, screen.height)
        let targetAspect = safeW / safeH
        let nearest = anchors.min { a, b in
            let diffA = abs(a.res.width / a.res.height - targetAspect)
            let diffB = abs(b.res.width / b.res.height - targetAspect)
            if abs(diffA - diffB) > 0.015 { return diffA < diffB }
            return hypot(a.res.width - safeW, a.res.height - safeH) < hypot(b.res.width - safeW, b.res.height - safeH)
        } ?? (res: CGSize(width: 1170, height: 2532), canvas: CGSize(width: 915, height: 1148))
        let ratioW = nearest.canvas.width / nearest.res.width
        let ratioH = nearest.canvas.height / nearest.res.height
        return CGSize(width: max(60, (safeW * ratioW).rounded()), height: max(80, (safeH * ratioH).rounded()))
    }

    static func keypadCanvasSizeForDevice() -> CGSize {
        keypadCanvasSize(forScreen: wallpaperSize())
    }

    // MARK: - Цветокоррекция и фильтры

    /// EXIF-нормализация + цветокоррекция + фильтр. Возвращает изображение с orientation = .up.
    /// - Parameter maxDimension: ограничение рабочей стороны (для превью — меньше, для рендера — с запасом на зум).
    static func adjusted(_ photo: UIImage, settings raw: PasscodePhotoSettings, maxDimension: CGFloat? = nil) -> UIImage? {
        let settings = raw.normalized()
        let normalized = photo.normalizedForEditing(maxDimension: maxDimension ?? 4096)
        guard normalized.size.width > 0, normalized.size.height > 0 else { return nil }
        guard let cg = normalized.cgImage else { return normalized }
        let input = CIImage(cgImage: cg)
        let output = adjustedCI(input, settings: settings)
        guard let rendered = ciContext.createCGImage(output, from: CGRect(x: 0, y: 0, width: cg.width, height: cg.height)) else {
            return normalized
        }
        return UIImage(cgImage: rendered, scale: 1, orientation: .up)
    }

    private static func adjustedCI(_ input: CIImage, settings: PasscodePhotoSettings) -> CIImage {
        var ci = input

        if settings.brightness != 0 || settings.contrast != 0 || settings.saturation != 0 {
            let controls = CIFilter.colorControls()
            controls.inputImage = ci
            controls.brightness = Float(settings.brightness)
            controls.contrast = Float(1.0 + settings.contrast)
            controls.saturation = Float(1.0 + settings.saturation)
            ci = controls.outputImage ?? ci
        }

        if settings.temperature != 0 || settings.tint != 0 {
            let temperature = CIFilter.temperatureAndTint()
            temperature.inputImage = ci
            temperature.neutral = CIVector(x: 6500, y: 0)
            temperature.targetNeutral = CIVector(x: CGFloat(6500 + settings.temperature * 2500),
                                                 y: CGFloat(settings.tint * 100))
            ci = temperature.outputImage ?? ci
        }

        switch settings.filter {
        case .original:
            break
        case .blackAndWhite:
            let mono = CIFilter.photoEffectMono()
            mono.inputImage = ci
            ci = mono.outputImage ?? ci
        case .noir:
            let noir = CIFilter.photoEffectNoir()
            noir.inputImage = ci
            ci = noir.outputImage ?? ci
        case .sepia:
            let sepia = CIFilter.sepiaTone()
            sepia.inputImage = ci
            sepia.intensity = 0.9
            ci = sepia.outputImage ?? ci
        case .vivid:
            let vivid = CIFilter.colorControls()
            vivid.inputImage = ci
            vivid.saturation = 1.35
            vivid.contrast = 1.08
            vivid.brightness = 0.02
            ci = vivid.outputImage ?? ci
        case .cool:
            let cool = CIFilter.temperatureAndTint()
            cool.inputImage = ci
            cool.neutral = CIVector(x: 6500, y: 0)
            cool.targetNeutral = CIVector(x: 5300, y: -12)
            ci = cool.outputImage ?? ci
        case .warm:
            let warm = CIFilter.temperatureAndTint()
            warm.inputImage = ci
            warm.neutral = CIVector(x: 6500, y: 0)
            warm.targetNeutral = CIVector(x: 8300, y: 14)
            ci = warm.outputImage ?? ci
        case .fade:
            let fade = CIFilter.colorControls()
            fade.inputImage = ci
            fade.saturation = 0.72
            fade.contrast = 0.86
            fade.brightness = 0.07
            ci = fade.outputImage ?? ci
        }

        return ci
    }

    // MARK: - Геометрия

    /// Рисует уже обработанное (adjusted) изображение в кадр с учётом всех настроек.
    /// - Parameters:
    ///   - targetRect: прямоугольник, относительно которого считается fit/fill и центр сдвига.
    ///     Для обоев это весь холст, для клавиши — круг.
    ///   - clipPath: необязательная маска в координатах холста (круг для клетки клавиатуры).
    ///   - opaque: true — непрозрачный чёрный фон (обои), false — прозрачный (PNG клавиши).
    static func composite(base: UIImage, settings raw: PasscodePhotoSettings,
                          targetRect: CGRect, canvasSize: CGSize,
                          clipPath: CGPath? = nil, opaque: Bool) -> UIImage? {
        let settings = raw.normalized()
        guard canvasSize.width > 0, canvasSize.height > 0,
              targetRect.width > 0, targetRect.height > 0,
              base.size.width > 0, base.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: canvasSize, format: format).image { context in
            let cg = context.cgContext
            let full = CGRect(origin: .zero, size: canvasSize)
            if opaque {
                UIColor.black.setFill()
                cg.fill(full)
            } else {
                cg.clear(full)
            }
            cg.saveGState()
            if let clipPath {
                cg.addPath(clipPath)
                cg.clip()
            }
            let imgW = base.size.width
            let imgH = base.size.height
            let fitScale = settings.fit == .fill
                ? max(targetRect.width / imgW, targetRect.height / imgH)
                : min(targetRect.width / imgW, targetRect.height / imgH)
            let scale = fitScale * CGFloat(settings.zoom)
            let center = CGPoint(x: targetRect.midX + CGFloat(settings.offsetX) * targetRect.width,
                                 y: targetRect.midY + CGFloat(settings.offsetY) * targetRect.height)
            cg.translateBy(x: center.x, y: center.y)
            cg.rotate(by: CGFloat(settings.totalAngle) * .pi / 180)
            let sx = settings.fit == .stretch ? targetRect.width / imgW * CGFloat(settings.zoom) : scale
            let sy = settings.fit == .stretch ? targetRect.height / imgH * CGFloat(settings.zoom) : scale
            cg.scaleBy(x: sx * (settings.flipHorizontal ? -1 : 1),
                       y: sy * (settings.flipVertical ? -1 : 1))
            base.draw(in: CGRect(x: -imgW / 2, y: -imgH / 2, width: imgW, height: imgH),
                      blendMode: .normal, alpha: 1)
            cg.restoreGState()
        }
    }

    /// Готовые обои: processed-фото, вписанное в холст нативного разрешения.
    static func wallpaper(base: UIImage, settings: PasscodePhotoSettings, targetSize: CGSize) -> UIImage? {
        composite(base: base, settings: settings,
                  targetRect: CGRect(origin: .zero, size: targetSize),
                  canvasSize: targetSize, clipPath: nil, opaque: true)
    }

    /// Удобный одношаговый рендер обоев (сам применяет цветокоррекцию).
    static func renderWallpaper(photo: UIImage, settings: PasscodePhotoSettings, targetSize: CGSize) -> UIImage? {
        guard let base = adjusted(photo, settings: settings, maxDimension: max(targetSize.width, targetSize.height) * 1.6) else {
            return nil
        }
        return wallpaper(base: base, settings: settings, targetSize: targetSize)
    }
}

/// PNG-клетки клавиатуры для TelephonyUI: прозрачный квадрат, внутри круга — фото.
enum PasscodeKeypadRenderer {
    struct CellLayout: Equatable {
        let cellSize: CGSize
        let circleRect: CGRect
    }

    static func layout(forCanvas canvas: CGSize) -> CellLayout {
        let w = max(1, (canvas.width / 3).rounded())
        let h = max(1, (canvas.height / 4).rounded())
        let diameter = max(1, min(w, h, (0.75 * w).rounded()))
        let circle = CGRect(x: ((w - diameter) / 2).rounded(), y: ((h - diameter) / 2).rounded(),
                            width: diameter, height: diameter)
        return CellLayout(cellSize: CGSize(width: w, height: h), circleRect: circle)
    }

    /// Рендерит PNG для всех 10 цифр. Кружок один и тот же (edited-фото одинаково на каждой клавише).
    static func renderKeyPNGs(base: UIImage, settings: PasscodePhotoSettings, canvas: CGSize) -> [String: Data] {
        let layout = layout(forCanvas: canvas)
        if settings.sliceKeys == true {
            // One transformed image across the keypad; crop a different tile for each digit.
            let fullSize = CGSize(width: layout.cellSize.width * 3, height: layout.cellSize.height * 4)
            guard let full = PasscodePhotoRenderer.wallpaper(base: base, settings: settings, targetSize: fullSize) else { return [:] }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            var result: [String: Data] = [:]
            for key in PasscodeKeypadLayout.keyOrder {
                let pos = PasscodeKeypadLayout.gridPosition(for: key)
                let image = UIGraphicsImageRenderer(size: layout.cellSize, format: format).image { context in
                    context.cgContext.addEllipse(in: layout.circleRect)
                    context.cgContext.clip()
                    full.draw(at: CGPoint(x: -CGFloat(pos.column) * layout.cellSize.width,
                                          y: -CGFloat(pos.row) * layout.cellSize.height))
                }
                if let png = image.pngData() { result[key] = png }
            }
            return result
        }
        let path = CGPath(ellipseIn: layout.circleRect, transform: nil)
        guard let cell = PasscodePhotoRenderer.composite(base: base, settings: settings,
                                                         targetRect: layout.circleRect,
                                                         canvasSize: layout.cellSize,
                                                         clipPath: path, opaque: false),
              let png = cell.pngData(), !png.isEmpty else { return [:] }
        var result: [String: Data] = [:]
        for key in PasscodeKeypadLayout.keyOrder { result[key] = png }
        return result
    }
}
