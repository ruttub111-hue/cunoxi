import UIKit

enum ImageStore {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    static func save(_ image: UIImage, in project: WallpaperProject) -> String? {
        try? FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
        let fileName = UUID().uuidString + ".png"
        let url = project.folderURL.appendingPathComponent(fileName)
        let normalized = image.normalizedForEditing()
        guard let data = normalized.pngData() else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            cache.setObject(normalized, forKey: url.path as NSString,
                            cost: Int(normalized.size.width * normalized.size.height * 4))
            return fileName
        } catch {
            return nil
        }
    }

    static func load(fileName: String, in project: WallpaperProject) -> UIImage? {
        guard !fileName.isEmpty else { return nil }
        let url = project.folderURL.appendingPathComponent(fileName)
        guard URL(fileURLWithPath: fileName).lastPathComponent == fileName else { return nil }
        if let cached = cache.object(forKey: url.path as NSString) { return cached }
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        let normalized = image.normalizedForEditing()
        cache.setObject(normalized, forKey: url.path as NSString,
                        cost: Int(normalized.size.width * normalized.size.height * 4))
        return normalized
    }
}

extension UIImage {
    /// UIImage.draw applies all eight EXIF orientations, including mirrored photos.
    func normalizedForEditing(maxDimension: CGFloat = 3072) -> UIImage {
        let pixelSize = CGSize(width: size.width * scale, height: size.height * scale)
        guard pixelSize.width > 0, pixelSize.height > 0 else { return self }
        let factor = min(1, maxDimension / max(pixelSize.width, pixelSize.height))
        let target = CGSize(width: max(1, (pixelSize.width * factor).rounded()),
                            height: max(1, (pixelSize.height * factor).rounded()))
        if imageOrientation == .up, scale == 1, factor == 1 { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
