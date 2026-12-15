import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

enum ImageAdjustments {
    private static let context = CIContext()

    static func apply(to image: UIImage, brightness: Double, contrast: Double, saturation: Double) -> UIImage? {
        guard brightness != 0 || contrast != 0 || saturation != 0, let cg = image.cgImage else {
            return image
        }
        let filter = CIFilter.colorControls()
        filter.inputImage = CIImage(cgImage: cg)
        filter.brightness = Float(brightness)
        filter.contrast = Float(1.0 + contrast)
        filter.saturation = Float(1.0 + saturation)

        guard let output = filter.outputImage,
              let outCG = context.createCGImage(output, from: output.extent) else {
            return image
        }
        return UIImage(cgImage: outCG)
    }

    /// Приглушённый вариант для предпросмотра AOD (используется там, где нужен
    /// самостоятельный UIImage, а не SwiftUI-модификатор).
    static func aodVariant(of image: UIImage) -> UIImage? {
        apply(to: image, brightness: -0.55, contrast: -0.1, saturation: -0.85)
    }
}
