import UIKit

/// Renders the chosen photo as a native-resolution lock/passcode wallpaper,
/// applying the same transform the Passcode tab preview shows.
enum PasscodeRenderer {
    /// Native pixel size of the device screen in portrait.
    static func wallpaperSize() -> CGSize {
        let bounds = UIScreen.main.nativeBounds.size
        guard bounds.width > 0, bounds.height > 0 else {
            return CGSize(width: 1179, height: 2556)
        }
        return CGSize(width: max(bounds.width, bounds.height), height: min(bounds.width, bounds.height))
    }

    static func render(photo: UIImage, zoom: Double, angle: Double,
                       offsetX: Double, offsetY: Double, targetSize: CGSize) -> UIImage? {
        guard targetSize.width > 0, targetSize.height > 0 else { return nil }
        let normalized = photo.normalizedForEditing(maxDimension: max(targetSize.width, targetSize.height) * 1.5)
        let sourceSize = normalized.size
        guard sourceSize.width > 0, sourceSize.height > 0 else { return nil }

        let fill = max(targetSize.width / sourceSize.width, targetSize.height / sourceSize.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: targetSize, format: format).image { context in
            let cg = context.cgContext
            UIColor.black.setFill()
            cg.fill(CGRect(origin: .zero, size: targetSize))

            cg.saveGState()
            cg.translateBy(x: targetSize.width / 2 + CGFloat(offsetX) * targetSize.width,
                            y: targetSize.height / 2 + CGFloat(offsetY) * targetSize.height)
            cg.rotate(by: CGFloat(angle) * .pi / 180)
            let drawScale = fill * CGFloat(max(0.05, zoom))
            cg.scaleBy(x: drawScale, y: drawScale)
            normalized.draw(in: CGRect(x: -sourceSize.width / 2,
                                       y: -sourceSize.height / 2,
                                       width: sourceSize.width,
                                       height: sourceSize.height))
            cg.restoreGState()
        }
    }
}
