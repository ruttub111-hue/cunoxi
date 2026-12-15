import Foundation

struct WallpaperProject: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String = "Новый проект"
    var layers: [WallpaperLayer] = []
    var showOnLockScreen: Bool = true
    var enableAOD: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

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

    private var indexURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("projects_index.json")
    }

    init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([WallpaperProject].self, from: data) else {
            return
        }
        projects = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        try? data.write(to: indexURL, options: .atomic)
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
        save()
    }

    func delete(_ project: WallpaperProject) {
        projects.removeAll { $0.id == project.id }
        try? FileManager.default.removeItem(at: project.folderURL)
        save()
    }
}
