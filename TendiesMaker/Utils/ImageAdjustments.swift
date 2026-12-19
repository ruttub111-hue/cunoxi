import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

enum ImageAdjustments {
    private static let context = CIContext()

    /// Полный пайплайн цветокоррекции + фильтр для фото-слоя, в одном месте —
    /// используется и в живом превью, и при экспорте, чтобы они не расходились.
    static func apply(to image: UIImage, data: PhotoLayerData) -> UIImage? {
        let normalized = image.normalizedForEditing()
        guard let cg = normalized.cgImage else { return normalized }
        if data.brightness == 0, data.contrast == 0, data.saturation == 0,
           data.temperature == 0, data.tint == 0, data.filter == .original {
            return normalized
        }
        var ci = CIImage(cgImage: cg)

        if data.brightness != 0 || data.contrast != 0 || data.saturation != 0 {
            let colorControls = CIFilter.colorControls()
            colorControls.inputImage = ci
            colorControls.brightness = Float(data.brightness)
            colorControls.contrast = Float(1.0 + data.contrast)
            colorControls.saturation = Float(1.0 + data.saturation)
            ci = colorControls.outputImage ?? ci
        }

        if data.temperature != 0 || data.tint != 0 {
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = ci
            // Нейтральная точка ~6500K, сдвигаем в обе стороны на разумный диапазон
            let neutralTemp = 6500 + Float(data.temperature) * 2500
            let neutralTint = Float(data.tint) * 100
            temperatureFilter.neutral = CIVector(x: 6500, y: 0)
            temperatureFilter.targetNeutral = CIVector(x: CGFloat(neutralTemp), y: CGFloat(neutralTint))
            ci = temperatureFilter.outputImage ?? ci
        }

        switch data.filter {
        case .original:
            break
        case .blackAndWhite:
            let mono = CIFilter.photoEffectMono()
            mono.inputImage = ci
            ci = mono.outputImage ?? ci
        case .blackAndWhiteContrast:
            let mono = CIFilter.photoEffectNoir()
            mono.inputImage = ci
            ci = mono.outputImage ?? ci
        case .sepia:
            let sepia = CIFilter.sepiaTone()
            sepia.inputImage = ci
            sepia.intensity = 0.9
            ci = sepia.outputImage ?? ci
        }

        guard let outCG = context.createCGImage(ci, from: ci.extent) else { return image }
        return UIImage(cgImage: outCG, scale: normalized.scale, orientation: .up)
    }

    /// Приглушённый вариант для предпросмотра AOD.
    static func aodVariant(of image: UIImage) -> UIImage? {
        let normalized = image.normalizedForEditing()
        guard let cg = normalized.cgImage else { return normalized }
        let filter = CIFilter.colorControls()
        filter.inputImage = CIImage(cgImage: cg)
        filter.brightness = -0.55
        filter.contrast = 0.9
        filter.saturation = 0.15
        guard let output = filter.outputImage,
              let outCG = context.createCGImage(output, from: output.extent) else { return image }
        return UIImage(cgImage: outCG)
    }
}
