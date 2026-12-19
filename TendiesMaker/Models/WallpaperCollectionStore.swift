import Foundation
import Combine
import UIKit
import Photos

struct SavedWallpaper: Identifiable, Codable, Hashable {
    var id = UUID()
    let name: String
    var createdAt = Date()
    let states: [String]
    var packageName: String?
    var folderURL: URL { WallpaperCollectionStore.directory.appendingPathComponent(id.uuidString, isDirectory: true) }
    func imageURL(_ state: String) -> URL { folderURL.appendingPathComponent(state + ".png") }
}

final class WallpaperCollectionStore: ObservableObject {
    @Published private(set) var wallpapers: [SavedWallpaper] = []
    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Collections", isDirectory: true)
    }
    private var indexURL: URL { Self.directory.appendingPathComponent("index.json") }
    init() {
        if let data = try? Data(contentsOf: indexURL),
           let saved = try? JSONDecoder().decode([SavedWallpaper].self, from: data) { wallpapers = saved }
    }
    private func persist(_ list: [SavedWallpaper]) throws {
        try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(list).write(to: indexURL, options: .atomic)
        wallpapers = list
    }

    @MainActor
    func capture(_ project: WallpaperProject, includeMotion: Bool = false, onProgress: ((Double) -> Void)? = nil) async throws -> SavedWallpaper {
        let states: [(String, PreviewState)] = project.enableAOD
            ? [("Lock", .locked), ("Unlock", .unlocked), ("AOD", .aod)]
            : [("Lock", .locked), ("Unlock", .unlocked)]
        let wallpaper = SavedWallpaper(name: project.name, states: states.map(\.0))
        var images: [(String, UIImage)] = []
        for (name, state) in states {
            guard let image = TendiesExporter.renderState(project: project, state: state,
                size: CGSize(width: 1179, height: 2556)) else { throw MediaError.encoding }
            images.append((name, image))
            await Task.yield()
        }
        let captured = images
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try FileManager.default.createDirectory(at: wallpaper.folderURL, withIntermediateDirectories: true)
                    for (name, image) in captured {
                        guard let data = image.pngData() else { throw MediaError.encoding }
                        try data.write(to: wallpaper.imageURL(name), options: .atomic)
                    }
                    continuation.resume()
                } catch {
                    try? FileManager.default.removeItem(at: wallpaper.folderURL)
                    continuation.resume(throwing: error)
                }
            }
        }
        do {
            if includeMotion { try await WallpaperMotionStore.capture(project, folder: wallpaper.folderURL, onProgress: onProgress) }
            try persist([wallpaper] + wallpapers)
        }
        catch { try? FileManager.default.removeItem(at: wallpaper.folderURL); throw error }
        return wallpaper
    }

    @discardableResult
    func importPackage(_ url: URL) throws -> SavedWallpaper {
        let wallpaper = try Self.prepareImport(url)
        do { try persist([wallpaper] + wallpapers) }
        catch { try? FileManager.default.removeItem(at: wallpaper.folderURL); throw error }
        return wallpaper
    }

    @MainActor
    func importPackageAsync(_ url: URL) async throws -> SavedWallpaper {
        let wallpaper = try await Task.detached(priority: .userInitiated) { try Self.prepareImport(url) }.value
        do { try persist([wallpaper] + wallpapers) }
        catch { try? FileManager.default.removeItem(at: wallpaper.folderURL); throw error }
        return wallpaper
    }

    private static func prepareImport(_ url: URL) throws -> SavedWallpaper {
        guard url.pathExtension.lowercased() == "tendies" else { throw CollectionError.wrongType }
        let parsed = try TendiesArchive.read(url)
        var states: [String] = []
        if parsed.lockPreview != nil { states.append("Lock") }
        if parsed.homePreview != nil { states.append("Unlock") }
        var wallpaper = SavedWallpaper(name: parsed.posters.first?.displayName ?? url.deletingPathExtension().lastPathComponent, states: states)
        wallpaper.packageName = "wallpaper.tendies"
        let fm = FileManager.default
        try fm.createDirectory(at: wallpaper.folderURL, withIntermediateDirectories: true)
        do {
            try fm.copyItem(at: url, to: wallpaper.folderURL.appendingPathComponent("wallpaper.tendies"))
            if let data = parsed.lockPreview { try data.write(to: wallpaper.imageURL("Lock"), options: .atomic) }
            if let data = parsed.homePreview { try data.write(to: wallpaper.imageURL("Unlock"), options: .atomic) }
        } catch { try? fm.removeItem(at: wallpaper.folderURL); throw error }
        return wallpaper
    }

    func clearCatalog() throws {
        let previous = wallpapers
        try persist([])
        var firstError: Error?
        for wallpaper in previous {
            do {
                if FileManager.default.fileExists(atPath: wallpaper.folderURL.path) { try FileManager.default.removeItem(at: wallpaper.folderURL) }
            } catch { if firstError == nil { firstError = error } }
        }
        if let firstError { throw firstError }
    }

    func delete(_ wallpaper: SavedWallpaper) throws {
        // Save the index before removing assets so an index failure never loses a listed item.
        try persist(wallpapers.filter { $0.id != wallpaper.id })
        try FileManager.default.removeItem(at: wallpaper.folderURL)
    }

    @MainActor
    static func saveToPhotos(_ wallpaper: SavedWallpaper, state: String) async throws {
        guard wallpaper.states.contains(state) else { throw MediaError.encoding }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw CollectionError.photoPermission }
        let url = wallpaper.imageURL(state)
        guard FileManager.default.fileExists(atPath: url.path) else { throw MediaError.encoding }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
        }
    }
}

enum CollectionError: LocalizedError {
    case wrongType, photoPermission
    var errorDescription: String? {
        switch self {
        case .wrongType: return "Выбери файл с расширением .tendies."
        case .photoPermission: return "Разреши добавление изображений в Фото в настройках приложения."
        }
    }
}
