import SwiftUI
import UniformTypeIdentifiers

struct TendiesCategoryCard: View {
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Обои .tendies", systemImage: "photo.on.rectangle.angled")
                .font(.headline.weight(.bold)).foregroundStyle(.secondary).padding(.leading, 5)
            Button(action: open) {
                HStack(spacing: 13) {
                    TendiesMenuIcon(symbol: "photo.stack.fill", color: Color(red: 0.78, green: 0.08, blue: 0.87))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Анимированные обои").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                        Text("Импорт пакетов .tendies и сброс коллекций")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(white: 0.36))
                }.padding(.horizontal, 16).padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            }.buttonStyle(.plain)
        }
    }
}

struct TendiesMenuIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 31, height: 32).background(color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct WallpapersHubView: View {
    @ObservedObject var projects: ProjectsStore
    var onClose: () -> Void
    @EnvironmentObject private var collection: WallpaperCollectionStore
    @State private var importing = false
    @State private var catalog = false
    @State private var created: WallpaperProject?
    @State private var busy = false
    @State private var status = ""
    @State private var message: String?
    @State private var reset = false
    @State private var delete = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Управление обоями").font(.system(size: 20, weight: .bold)).padding(.leading, 16)
                    VStack(spacing: 0) {
                        menuRow("Каталог обоев", symbol: "square.grid.2x2.fill", color: .blue, chevron: true) { catalog = true }
                        separator
                        menuRow("Создать обои", symbol: "photo.badge.plus", color: Color(red: 0.78, green: 0.08, blue: 0.87), chevron: true) { created = projects.createProject() }
                        separator
                        menuRow("Импорт .tendies", symbol: "square.and.arrow.down.fill", color: .indigo) { importing = true }
                        separator
                        menuRow("Сбросить коллекции", symbol: "arrow.counterclockwise.circle.fill", color: .orange, tintText: .orange) { reset = true }
                        separator
                        menuRow("Удалить все обои", symbol: "trash.fill", color: .red, tintText: .red) { delete = true }
                    }.padding(.horizontal, 16).padding(.vertical, 5)
                        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .disabled(busy)
                    if busy {
                        HStack(spacing: 12) { ProgressView(); Text(status).font(.footnote).foregroundStyle(.secondary) }.padding(16)
                    }
                }.padding(.horizontal, 16).padding(.top, 18)
            }.background(Color.black).navigationTitle("Обои и постеры").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onClose) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 38, height: 38).background(Color(white: 0.08), in: Circle()) }.disabled(busy)
                    }
                }
                .fullScreenCover(isPresented: $catalog) { CollectionsView(title: "Каталог обоев", onClose: { catalog = false }) }
                .fullScreenCover(item: $created) { project in NavigationStack { EditorView(projectID: project.id, store: projects) } }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
                    switch result {
                    case .success(let url): Task { await importAndInstall(url) }
                    case .failure(let error): message = error.localizedDescription
                    }
                }
                .confirmationDialog("Сбросить коллекции?", isPresented: $reset, titleVisibility: .visible) {
                    Button("Сбросить коллекции") { Task { await resetCollections() } }
                } message: { Text("Будет запрошена очистка кэша PosterBoard и обновление галереи. Список сохранённых пакетов останется доступен.") }
                .confirmationDialog("Удалить все обои приложения?", isPresented: $delete, titleVisibility: .visible) {
                    Button("Удалить все обои", role: .destructive) { Task { await deleteAll() } }
                } message: { Text("Удалятся сохранённые и импортированные обои, а также постеры, установка которых зарегистрирована этой версией приложения. Проекты редактора останутся. Это действие нельзя отменить.") }
                .alert("Обои и постеры", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("ОК") { message = nil }
                } message: { Text(message ?? "") }
        }
    }
    private var separator: some View { Divider().overlay(Color.white.opacity(0.04)).padding(.leading, 44) }
    private func menuRow(_ title: String, symbol: String, color: Color, tintText: Color = .white, chevron: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                TendiesMenuIcon(symbol: symbol, color: color)
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(tintText)
                Spacer(minLength: 0)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, minHeight: 53, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @MainActor private func importAndInstall(_ url: URL) async {
        guard !busy else { return }; busy = true; status = "Проверяю и импортирую пакет…"
        defer { busy = false }
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let saved = try await collection.importPackageAsync(url)
            status = "Добавляю обои в PosterBoard…"
            let result = await Task.detached(priority: .userInitiated) { ProjectWallpaperApplication.install(saved) }.value
            if result.installed {
                message = result.posterOpened ? "Обои добавлены. Выбери их в галерее PosterBoard." : "Обои добавлены. Открой Настройки → Обои и выбери их в галерее."
            } else { message = (result.errorMessage ?? "Не удалось добавить обои.") + " Пакет сохранён в каталоге: можно повторить применение." }
        } catch { message = error.localizedDescription }
    }
    @MainActor private func resetCollections() async {
        guard !busy else { return }; busy = true; status = "Обновляю галерею…"; defer { busy = false }
        let opened = await Task.detached(priority: .userInitiated) { PasscodeWallpaperInstaller.refreshPosterBoard(clearCaches: true) }.value
        message = opened ? "Запрошен сброс кэша. Галерея PosterBoard открыта для обновления списка." : "Запрошен сброс кэша. Открой Настройки → Обои для обновления списка."
    }
    @MainActor private func deleteAll() async {
        guard !busy else { return }; busy = true; status = "Удаляю обои приложения…"; defer { busy = false }
        do {
            let count = try await Task.detached(priority: .userInitiated) { try PasscodeWallpaperInstaller.deleteManagedPosters() }.value
            try collection.clearCatalog()
            message = "Каталог очищен. Удалено зарегистрированных постеров: \(count)."
        } catch { message = "Удаление завершилось не полностью: " + error.localizedDescription }
    }
}
