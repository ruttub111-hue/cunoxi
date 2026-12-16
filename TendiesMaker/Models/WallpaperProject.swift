import Foundation
import Combine

struct WallpaperProject: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String = "Новый проект"
    var layers: [WallpaperLayer] = []
    var showOnLockScreen: Bool = true
    var enableAOD: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var previewLayers: [WallpaperLayer] {
        guard !showOnLockScreen else { return layers }
        return layers.map { layer in
            var copy = layer
            copy.showOnLocked = false
            return copy
        }
    }

    /// Папка проекта на диске (там же лежат файлы фото/видео слоёв), создаётся лениво.
    var folderURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Projects", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
    }
}

/// Хранит и персистит список проектов пользователя (аналог экрана "Обои" со скринов).
final class ProjectsStore: ObservableObject {
    @Published var projects: [WallpaperProject] = []
    @Published var deletedProjects: [WallpaperProject] = []
    @Published var storageError: String?
    private let saveQueue = DispatchQueue(label: "TendiesMaker.project-save", qos: .utility)
    private var pendingSave: DispatchWorkItem?
    private var trashURL: URL { indexURL.deletingLastPathComponent().appendingPathComponent("deleted_projects.json") }

    private var indexURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("projects_index.json")
    }

    init() {
        load()
        if let data = try? Data(contentsOf: trashURL),
           let decoded = try? JSONDecoder().decode([WallpaperProject].self, from: data) {
            deletedProjects = decoded
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([WallpaperProject].self, from: data) else {
            return
        }
        projects = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save() {
        scheduleSave(delay: 0)
    }

    private func scheduleSave(delay: TimeInterval) {
        pendingSave?.cancel()
        let current = projects
        let deleted = deletedProjects
        let index = indexURL
        let trash = trashURL
        let work = DispatchWorkItem { [weak self] in
            do {
                try JSONEncoder().encode(current).write(to: index, options: .atomic)
                try JSONEncoder().encode(deleted).write(to: trash, options: .atomic)
            } catch {
                DispatchQueue.main.async { self?.storageError = error.localizedDescription }
            }
        }
        pendingSave = work
        saveQueue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func flush() {
        pendingSave?.cancel()
        let current = projects, deleted = deletedProjects
        let index = indexURL, trash = trashURL
        do {
            try saveQueue.sync {
                try JSONEncoder().encode(current).write(to: index, options: .atomic)
                try JSONEncoder().encode(deleted).write(to: trash, options: .atomic)
            }
        } catch { storageError = error.localizedDescription }
    }

    func createProject() -> WallpaperProject {
        var project = WallpaperProject()
        project.name = "Новый проект"
        try? FileManager.default.createDirectory(at: project.folderURL, withIntermediateDirectories: true)
        projects.insert(project, at: 0)
        save()
        return project
    }

    func update(_ project: WallpaperProject) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        var updated = project
        updated.updatedAt = Date()
        projects[index] = updated
        projects.sort { $0.updatedAt > $1.updatedAt }
        scheduleSave(delay: 0.25)
    }

    func delete(_ project: WallpaperProject) {
        projects.removeAll { $0.id == project.id }
        deletedProjects.insert(project, at: 0)
        save()
    }

    func restore(_ project: WallpaperProject) {
        deletedProjects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
        save()
    }

    func permanentlyDelete(_ project: WallpaperProject) {
        do {
            if FileManager.default.fileExists(atPath: project.folderURL.path) {
                try FileManager.default.removeItem(at: project.folderURL)
            }
            deletedProjects.removeAll { $0.id == project.id }
            save()
        } catch { storageError = error.localizedDescription }
    }
}
