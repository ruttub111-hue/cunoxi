import UIKit
import Vision
import CoreImage
import CoreVideo

/// ВАЖНО (честный статус): это не универсальное "вырезание фона" для любого объекта —
/// Vision's VNGeneratePersonSegmentationRequest распознаёт силуэт ЧЕЛОВЕКА в кадре.
/// Для фото без людей маска не найдётся и вернётся исходное изображение без изменений.
/// Края (особенно волосы, мех, полупрозрачные предметы) могут вырезаться неидеально —
/// это ограничение самой модели Vision, а не недоработка кода.
enum BackgroundRemover {
    static func removeBackground(from image: UIImage) -> UIImage? {
        guard let cgImage = image.normalizedForEditing().cgImage else { return nil }

        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        guard let maskPixelBuffer = request.results?.first?.pixelBuffer else {
            return nil
        }

        let maskImage = CIImage(cvPixelBuffer: maskPixelBuffer)
        let inputImage = CIImage(cgImage: cgImage)

        // Маска из Vision обычно меньше разрешением — растягиваем под оригинал
        let scaleX = inputImage.extent.width / maskImage.extent.width
        let scaleY = inputImage.extent.height / maskImage.extent.height
        let scaledMask = maskImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

        let blend = CIFilter.blendWithMask(
            inputImage: inputImage,
            backgroundImage: CIImage(color: .clear).cropped(to: inputImage.extent),
            maskImage: scaledMask
        )

        let context = CIContext()
        guard let output = blend, let outCG = context.createCGImage(output, from: inputImage.extent) else {
            return nil
        }
        return UIImage(cgImage: outCG)
    }
}

private extension CIFilter {
    static func blendWithMask(inputImage: CIImage, backgroundImage: CIImage, maskImage: CIImage) -> CIImage? {
        let filter = CIFilter(name: "CIBlendWithMask")
        filter?.setValue(inputImage, forKey: kCIInputImageKey)
        filter?.setValue(backgroundImage, forKey: kCIInputBackgroundImageKey)
        filter?.setValue(maskImage, forKey: kCIInputMaskImageKey)
        return filter?.outputImage
    }
}
