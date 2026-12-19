import Foundation
import SwiftUI

struct WallpaperMotion {
    let lock: [Data]
    let home: [Data]
    let duration: Double
}

enum WallpaperMotionStore {
    private struct Manifest: Codable { let lock: [String]; let home: [String]; let duration: Double }
    @MainActor static func capture(_ project: WallpaperProject, folder: URL, onProgress: ((Double) -> Void)?) async throws {
        guard project.previewLayers.contains(where: { $0.kind == .particles && ($0.isVisible(in: .locked) || $0.isVisible(in: .unlocked)) }) else { return }
        let count = 96
        let size = CGSize(width: 780, height: 1690)
        let fm = FileManager.default
        let frameFolder = folder.appendingPathComponent("Motion", isDirectory: true)
        try fm.createDirectory(at: frameFolder, withIntermediateDirectories: true)
        var stateFiles: [[String]] = []
        for (stateIndex, state) in [PreviewState.locked, .unlocked].enumerated() {
            var files: [String] = []
            for frame in 0..<count {
                try Task.checkCancellation()
                let time = Double(frame) * ParticleSimulation.duration / Double(count)
                let file = "\(stateIndex)-\(frame).jpg"
                let data: Data? = autoreleasepool {
                    TendiesExporter.renderState(project: project, state: state, size: size, particleTime: time)?.jpegData(compressionQuality: 0.94)
                }
                guard let data else { throw MediaError.encoding }
                try data.write(to: frameFolder.appendingPathComponent(file), options: .atomic)
                files.append(file)
                onProgress?(Double(stateIndex * count + frame + 1) / Double(count * 2))
                await Task.yield()
            }
            stateFiles.append(files)
        }
        let manifest = Manifest(lock: stateFiles[0], home: stateFiles[1], duration: ParticleSimulation.duration)
        try JSONEncoder().encode(manifest).write(to: folder.appendingPathComponent("motion.json"), options: .atomic)
    }
    static func read(folder: URL) throws -> WallpaperMotion? {
        let url = folder.appendingPathComponent("motion.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url))
        guard manifest.duration.isFinite, manifest.duration > 0, manifest.duration <= 30,
              (2...120).contains(manifest.lock.count), (2...120).contains(manifest.home.count) else { throw MediaError.encoding }
        func read(_ files: [String]) throws -> [Data] {
            try files.map { file in
                guard URL(fileURLWithPath: file).lastPathComponent == file, !file.contains(".."), !file.contains("\\") else { throw MediaError.encoding }
                return try Data(contentsOf: folder.appendingPathComponent("Motion").appendingPathComponent(file))
            }
        }
        return try WallpaperMotion(lock: read(manifest.lock), home: read(manifest.home), duration: manifest.duration)
    }
}
