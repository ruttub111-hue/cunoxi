import UIKit

struct PasscodeArtwork {
    let image: UIImage
    var settings = PasscodePhotoSettings(fit: .fit)
}

enum IndependentKeyRenderer {
    /// Each source belongs to one digit. A background is never used as a key source.
    static func render(_ sources: [String: PasscodeArtwork], screen: CGSize) -> [String: Data] {
        let canvas = PasscodePhotoRenderer.keypadCanvasSize(forScreen: screen)
        let layout = PasscodeKeypadRenderer.layout(forCanvas: canvas)
        var result: [String: Data] = [:]
        for key in PasscodeKeypadLayout.keyOrder {
            guard let source = sources[key],
                  let base = PasscodePhotoRenderer.adjusted(source.image, settings: source.settings,
                      maxDimension: max(layout.cellSize.width, layout.cellSize.height) * 2),
                  let cell = PasscodePhotoRenderer.composite(base: base, settings: source.settings,
                      targetRect: layout.circleRect, canvasSize: layout.cellSize,
                      clipPath: CGPath(ellipseIn: layout.circleRect, transform: nil), opaque: false),
                  let png = cell.pngData() else { continue }
            result[key] = png
        }
        return result
    }

    static func background(_ source: PasscodeArtwork?, screen: CGSize) -> UIImage? {
        guard let source else { return nil }
        return PasscodePhotoRenderer.renderWallpaper(photo: source.image, settings: source.settings, targetSize: screen)
    }
}

/// Local draft: source photos and crop settings remain independent of preview/export PNGs.
enum PasscodeDraftStore {
    private struct Entry: Codable { let file: String; let settings: PasscodePhotoSettings }
    private struct Index: Codable { let keys: [String: Entry]; let background: Entry? }
    private static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("PasscodeDraft", isDirectory: true)
    }
    static func load() -> (keys: [String: PasscodeArtwork], background: PasscodeArtwork?) {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("index.json")),
              let index = try? JSONDecoder().decode(Index.self, from: data) else { return ([:], nil) }
        func read(_ entry: Entry) -> PasscodeArtwork? {
            guard !entry.file.contains("/"), !entry.file.contains(".."),
                  let image = UIImage(contentsOfFile: directory.appendingPathComponent(entry.file).path) else { return nil }
            return PasscodeArtwork(image: image, settings: entry.settings)
        }
        return (index.keys.filter { PasscodeKeypadLayout.keyOrder.contains($0.key) }.compactMapValues(read), index.background.flatMap(read))
    }
    static func save(keys: [String: PasscodeArtwork], background: PasscodeArtwork?) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var created: [URL] = []
        func write(_ source: PasscodeArtwork) throws -> Entry {
            guard let data = source.image.jpegData(compressionQuality: 0.94) else { throw MediaError.encoding }
            let file = UUID().uuidString + ".jpg"
            let url = directory.appendingPathComponent(file)
            try data.write(to: url, options: .atomic)
            created.append(url)
            return Entry(file: file, settings: source.settings.normalized())
        }
        do {
            let entries = try keys.mapValues(write)
            let bg = try background.map(write)
            let data = try JSONEncoder().encode(Index(keys: entries, background: bg))
            try data.write(to: directory.appendingPathComponent("index.json"), options: .atomic)
            let keep = Set(entries.values.map(\.file) + (bg.map { [$0.file] } ?? []))
            for url in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
                if url.pathExtension == "jpg", !keep.contains(url.lastPathComponent) { try? fm.removeItem(at: url) }
            }
        } catch {
            for url in created { try? fm.removeItem(at: url) }
            throw error
        }
    }
}
