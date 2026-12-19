import UIKit
import AVFoundation

enum ProjectVideo {
    static func importVideo(_ url: URL, project: WallpaperProject) async throws -> VideoLayerData {
        let name = try await MenuMedia.saveVideo(from: url)
        let generated = AppSettings.mediaDirectory.appendingPathComponent(name)
        let destination = project.folderURL.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: generated, to: destination)
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: destination))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1179, height: 2556)
            let result = try await generator.image(at: .zero)
            guard let thumbnail = ImageStore.save(UIImage(cgImage: result.image), in: project) else { throw MediaError.encoding }
            return VideoLayerData(fileName: name, thumbnailFileName: thumbnail)
        } catch {
            try? FileManager.default.removeItem(at: generated)
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
