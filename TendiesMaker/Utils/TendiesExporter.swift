import SwiftUI
import UIKit

/// ВАЖНО (честный статус, а не гарантия): .tendies — community-формат приложения
/// Tendies/Zeon для depth-обоев на джейлбрейке. У меня нет официальной спецификации
/// и нет образца реального файла для побайтовой сверки — структура ниже (zip с
/// Lock.png/Unlock.png/+AOD.png и Info.plist) собрана по общедоступному описанию
/// формата и не проверена в самом приложении Tendies или в PostBoard. Если найдёшь
/// рабочий образец .tendies — пришли, сверим и поправлю имена ключей/файлов.
enum TendiesExporter {

    struct ExportResult {
        let fileURL: URL
    }

    /// Рендерит стопку слоёв в финальное изображение для одного состояния экрана
    /// (обычное/AOD) через ImageRenderer — тот же код отрисовки, что в живом редакторе,
    /// так что экспорт гарантированно совпадает с тем, что видно на превью.
    @MainActor
    static func renderState(
        project: WallpaperProject,
        state: PreviewState,
        size: CGSize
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
            renderingStill: true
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

        if let files = try? FileManager.default.contentsOfDirectory(atPath: project.folderURL.path) {
            for file in files {
                let url = project.folderURL.appendingPathComponent(file)
                if let data = try? Data(contentsOf: url) {
                    zip.add(name: "assets/" + file, data: data)
                }
            }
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

        try? FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
        for (name, data) in entries where name.hasPrefix("assets/") {
            let fileName = String(name.dropFirst("assets/".count))
            guard !fileName.isEmpty,
                  URL(fileURLWithPath: fileName).lastPathComponent == fileName,
                  !fileName.contains("\\"), fileName != ".", fileName != ".." else { continue }
            let destination = project.folderURL.appendingPathComponent(fileName)
            try? data.write(to: destination, options: .atomic)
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
