import Foundation
import CoreGraphics
import ImageIO

/// Applies the captured project, without invoking the passcode theme engine.
enum ProjectWallpaperApplication {
    static func install(_ wallpaper: SavedWallpaper) -> PasscodeWallpaperInstallResult {
        do {
            let lock = try Data(contentsOf: wallpaper.imageURL("Lock"))
            let home = try Data(contentsOf: wallpaper.imageURL("Unlock"))
            guard let size = pixelSize(lock), pixelSize(home) == size else {
                throw NSError(domain: "ProjectWallpaper", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Изображения проекта повреждены или имеют разные размеры. Сохрани обои ещё раз."
                ])
            }
            let motion = try WallpaperMotionStore.read(folder: wallpaper.folderURL)
            return PasscodeWallpaperInstaller.install(lockPNG: lock, homePNG: home, motion: motion,
                pixelSize: size, name: wallpaper.name + (motion == nil ? "" : " · анимация"), onStep: { _ in })
        } catch {
            var result = PasscodeWallpaperInstallResult()
            result.errorMessage = error.localizedDescription
            return result
        }
    }

    private static func pixelSize(_ data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              width.intValue > 1, height.intValue > 1 else { return nil }
        return CGSize(width: width.doubleValue, height: height.doubleValue)
    }
}
