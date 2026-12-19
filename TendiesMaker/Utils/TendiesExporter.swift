import SwiftUI
import UIKit

/// Legacy experimental container: PNG states and metadata inside a ZIP.
/// Compatibility with external .tendies importers has not been validated.
/// The supported system-wallpaper flow exports PNG through Collections and Photos.
enum TendiesExporter {

    struct ExportResult {
        let fileURL: URL
    }

    /// Static wallpaper render; system clock, home icons and the pet are excluded.
    @MainActor
    static func renderState(
        project: WallpaperProject,
        state: PreviewState,
        size: CGSize,
        particleTime: Double? = nil
    ) -> UIImage? {
        let timeText: String = {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            return f.string(from: Date())
        }()
        let view = LayerStackView(
            layers: project.previewLayers,
            state: state,
            imagesProvider: { ImageStore.load(fileName: $0, in: project) },
            showClock: false,
            timeText: timeText,
            isPlaying: false,
            renderingStill: true,
            particleTime: particleTime
        )
        .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        renderer.proposedSize = .init(size)
        return renderer.uiImage
    }

    /// Собирает .tendies — готовые изображения для установки обоев.
    @MainActor
    static func exportTendies(project: WallpaperProject, screenSize: CGSize) -> ExportResult? {
        guard let lockImage = renderState(project: project, state: .locked, size: screenSize) else {
            return nil
        }
        let zip = SimpleZip()

        if let data = lockImage.pngData() {
            zip.add(name: "Lock.png", data: data)
        }
        if let unlockImage = renderState(project: project, state: .unlocked, size: screenSize),
           let data = unlockImage.pngData() {
            zip.add(name: "Unlock.png", data: data)
        }
        if project.enableAOD,
           let aodImage = renderState(project: project, state: .aod, size: screenSize),
           let data = aodImage.pngData() {
            zip.add(name: "AOD.png", data: data)
        }

        let plist: [String: Any] = [
            "name": project.name,
            "type": "Wallpaper",
            "version": "1.0",
            "width": Int(screenSize.width),
            "height": Int(screenSize.height),
            "showOnLockScreen": project.showOnLockScreen,
            "supportsAOD": project.enableAOD,
            "generatedBy": "TendiesMaker"
        ]
        if let plistData = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            zip.add(name: "Info.plist", data: plistData)
        }

        return write(zip: zip, name: project.name, extension: "tendies")
    }

    /// Собирает .tendmake — полный редактируемый проект (все слои + картинки),
    /// чтобы его можно было импортировать обратно и продолжить редактирование.
    static func exportProjectFile(project: WallpaperProject) -> ExportResult? {
        let zip = SimpleZip()

        guard let projectData = try? JSONEncoder().encode(project) else { return nil }
        zip.add(name: "project.json", data: projectData)

        let files = Set(project.layers.flatMap { layer in
            [layer.photo?.fileName, layer.video?.fileName, layer.video?.thumbnailFileName].compactMap { $0 }
        }.filter { !$0.isEmpty })
        for file in files.sorted() {
            guard URL(fileURLWithPath: file).lastPathComponent == file,
                  !file.contains("\\"), file != ".", file != "..",
                  let data = try? Data(contentsOf: project.folderURL.appendingPathComponent(file)) else { return nil }
            zip.add(name: "assets/" + file, data: data)
        }

        return write(zip: zip, name: project.name, extension: "tendmake")
    }

    /// Импортирует .tendmake, созданный этим же экспортёром: восстанавливает проект
    /// (вместе с файлами фото/видео) в Documents/Projects и возвращает его.
    static func importProjectFile(from url: URL) -> WallpaperProject? {
        guard let zipData = try? Data(contentsOf: url) else { return nil }
        let entries = SimpleZipReader.readEntries(from: zipData)
        guard let projectData = entries["project.json"],
              var project = try? JSONDecoder().decode(WallpaperProject.self, from: projectData) else {
            return nil
        }
        // Новый id, чтобы импорт не конфликтовал с уже существующим проектом на устройстве
        project.id = UUID()
        project.updatedAt = Date()

        guard project.layers.count <= 256 else { return nil }
        let references = project.layers.flatMap { layer in
            [layer.photo?.fileName, layer.video?.fileName, layer.video?.thumbnailFileName].compactMap { $0 }
        }.filter { !$0.isEmpty }
        guard references.allSatisfy({ file in
            URL(fileURLWithPath: file).lastPathComponent == file && !file.contains("\\") &&
                file != "." && file != ".." && entries["assets/" + file] != nil
        }) else { return nil }
        do {
            try FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
            for (name, data) in entries where name.hasPrefix("assets/") {
            let fileName = String(name.dropFirst("assets/".count))
            guard !fileName.isEmpty,
                  URL(fileURLWithPath: fileName).lastPathComponent == fileName,
                  !fileName.contains("\\"), fileName != ".", fileName != ".." else { continue }
            let destination = project.folderURL.appendingPathComponent(fileName)
                try data.write(to: destination, options: .atomic)
            }
        } catch {
            try? FileManager.default.removeItem(at: project.folderURL)
            return nil
        }
        return project
    }

    private static func write(zip: SimpleZip, name: String, extension ext: String) -> ExportResult? {
        let safeName = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
        let fileName = (safeName.isEmpty ? "Project" : safeName) + "." + ext
        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try zip.finalize().write(to: tmpURL, options: .atomic)
            return ExportResult(fileURL: tmpURL)
        } catch {
            return nil
        }
    }
}
