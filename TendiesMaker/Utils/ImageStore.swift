import UIKit

enum ImageStore {
    static func save(_ image: UIImage, in project: WallpaperProject) -> String? {
        try? FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
        let fileName = UUID().uuidString + ".jpg"
        let url = project.folderURL.appendingPathComponent(fileName)
        guard let data = image.jpegData(compressionQuality: 0.92) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func load(fileName: String, in project: WallpaperProject) -> UIImage? {
        guard !fileName.isEmpty else { return nil }
        let url = project.folderURL.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}
