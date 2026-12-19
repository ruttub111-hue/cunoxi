import Foundation
import CoreGraphics
import ImageIO

/// Applies the captured project, without invoking the passcode theme engine.
enum ProjectWallpaperApplication {
    static func install(_ wallpaper: SavedWallpaper) -> PasscodeWallpaperInstallResult {
        do {
            let posters: [PasscodePoster]
            if let name = wallpaper.packageName {
                guard URL(fileURLWithPath: name).lastPathComponent == name, !name.contains("\\") else { throw MediaError.encoding }
                posters = try TendiesArchive.read(wallpaper.folderURL.appendingPathComponent(name)).posters
            } else { posters = [try makePoster(wallpaper)] }
            return PasscodeWallpaperInstaller.installPosters(posters, onStep: { _ in })
        } catch {
            var result = PasscodeWallpaperInstallResult()
            result.errorMessage = error.localizedDescription
            return result
        }
    }
    static func makePoster(_ wallpaper: SavedWallpaper) throws -> PasscodePoster {
        let lock = try Data(contentsOf: wallpaper.imageURL("Lock"))
        let home = try Data(contentsOf: wallpaper.imageURL("Unlock"))
        guard let size = pixelSize(lock), pixelSize(home) == size else {
            throw TendiesArchiveError.invalid("Изображения проекта повреждены или имеют разные размеры. Сохрани обои ещё раз.")
        }
        let motion = try WallpaperMotionStore.read(folder: wallpaper.folderURL)
        guard let poster = PasscodePosterBuilder.make(lockPNG: lock, homePNG: home, motion: motion,
            pixelSize: size, name: wallpaper.name + (motion == nil ? "" : " · анимация")) else { throw MediaError.encoding }
        return poster
    }
    static func export(_ wallpaper: SavedWallpaper) throws -> URL {
        if let name = wallpaper.packageName {
            guard URL(fileURLWithPath: name).lastPathComponent == name, !name.contains("\\") else { throw MediaError.encoding }
            return wallpaper.folderURL.appendingPathComponent(name)
        }
        return try TendiesArchive.export([makePoster(wallpaper)], name: wallpaper.name)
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
