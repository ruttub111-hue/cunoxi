import SwiftUI

struct CollectionsView: View {
    var title = "Коллекции"
    var onClose: (() -> Void)? = nil
    @EnvironmentObject private var collection: WallpaperCollectionStore
    @State private var selected: SavedWallpaper?
    @State private var error: String?
    @State private var deleting: SavedWallpaper?
    var body: some View {
        NavigationStack {
            ZStack {
                MenuBackground()
                if collection.wallpapers.isEmpty {
                    ContentUnavailableView("Здесь будут твои обои", systemImage: "square.grid.3x3",
                        description: Text("Импортируй .tendies или создай обои через «Создать обои»."))
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 18) {
                            ForEach(collection.wallpapers) { wallpaper in
                                Button { selected = wallpaper } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        CollectionThumbnail(wallpaper: wallpaper)
                                            .aspectRatio(0.65, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 22))
                                        Text(wallpaper.name).font(.subheadline.bold()).lineLimit(1).foregroundStyle(.white)
                                        Text(wallpaper.createdAt, style: .date).font(.caption).foregroundStyle(.secondary)
                                    }
                                }.buttonStyle(.plain)
                                    .contextMenu { Button("Удалить", role: .destructive) { deleting = wallpaper } }
                            }
                        }.padding(20)
                    }
                }
            }.navigationTitle(title)
                .toolbar { if let onClose { ToolbarItem(placement: .topBarLeading) { Button(action: onClose) { Image(systemName: "chevron.left").foregroundStyle(.white).frame(width: 38, height: 38).background(Color(white: 0.1), in: Circle()) } } } }
                .sheet(item: $selected) { WallpaperApplySheet(wallpaper: $0) }
                .confirmationDialog("Удалить обои из коллекции?", isPresented: Binding(
                    get: { deleting != nil }, set: { if !$0 { deleting = nil } }
                ), titleVisibility: .visible) {
                    if let wallpaper = deleting {
                        Button("Удалить", role: .destructive) {
                            do { try collection.delete(wallpaper) } catch { self.error = error.localizedDescription }
                            deleting = nil
                        }
                    }
                }
                .alert("Коллекции", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("ОК") { error = nil }
                } message: { Text(error ?? "") }
        }
    }
}

struct CollectionThumbnail: View {
    let wallpaper: SavedWallpaper
    var state = "Lock"
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Color(white: 0.08)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: "photo.stack").font(.largeTitle).foregroundStyle(.secondary) }
        }.clipped()
            .task(id: wallpaper.id.uuidString + state) {
                let url = wallpaper.imageURL(state)
                let loaded: UIImage? = await withCheckedContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async {
                        continuation.resume(returning: UIImage(contentsOfFile: url.path)?.normalizedForEditing(maxDimension: 1200))
                    }
                }
                guard !Task.isCancelled else { return }
                image = loaded
            }
    }
}

struct WallpaperApplySheet: View {
    let wallpaper: SavedWallpaper
    @Environment(\.dismiss) private var dismiss
    @State private var state = "Lock"
    @State private var busy = false
    @State private var saved = false
    @State private var message: String?
    @State private var share = false
    @State private var shareURL: URL?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    CollectionThumbnail(wallpaper: wallpaper, state: state)
                        .frame(width: 180, height: 390).clipShape(RoundedRectangle(cornerRadius: 28))
                    Button {
                        busy = true
                        Task { @MainActor in
                            let result = await Task.detached(priority: .userInitiated) { ProjectWallpaperApplication.install(wallpaper) }.value
                            busy = false
                            message = result.installed ? (result.posterOpened ? "Обои добавлены. Выбери их в галерее PosterBoard." : "Обои добавлены. Открой Настройки → Обои и выбери их в галерее.") : (result.errorMessage ?? "Не удалось установить пакет.")
                        }
                    } label: {
                        Label("Применить в PosterBoard", systemImage: "photo.badge.checkmark")
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }.buttonStyle(.borderedProminent).disabled(busy)
                    if !wallpaper.states.isEmpty {
                        Picker("Экран", selection: $state) {
                            ForEach(wallpaper.states, id: \.self) { value in Text(title(value)).tag(value) }
                        }.pickerStyle(.segmented).disabled(busy).onChange(of: state) { _, _ in saved = false }
                        Button {
                            busy = true
                            Task {
                                do {
                                    try await WallpaperCollectionStore.saveToPhotos(wallpaper, state: state)
                                    saved = true
                                } catch { message = error.localizedDescription }
                                busy = false
                            }
                        } label: {
                            Label(saved ? "Сохранено в Фото" : "Сохранить в Фото", systemImage: saved ? "checkmark.circle.fill" : "square.and.arrow.down")
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                        }.buttonStyle(.borderedProminent).disabled(busy || saved)
                        if busy { ProgressView() }
                        Button("Открыть настройку обоев") { openWallpaperSettings() }.buttonStyle(.bordered).disabled(!saved)
                        Text("После сохранения: Настройки → Обои → Добавить новые обои → Фото. Для главного экрана выбери изображение «Разблок». iOS может открыть только главный экран настроек — тогда выбери раздел «Обои» вручную.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("Готовый пакет .tendies. Нажми «Применить в PosterBoard», чтобы добавить его в системную галерею.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        busy = true
                        Task { @MainActor in
                            do {
                                shareURL = try await Task.detached(priority: .userInitiated) { try ProjectWallpaperApplication.export(wallpaper) }.value
                                share = true
                            } catch { message = error.localizedDescription }
                            busy = false
                        }
                    } label: { Label("Поделиться .tendies", systemImage: "square.and.arrow.up") }.disabled(busy)
                    Text("После добавления выбери постер в системной галерее. Сохранение в Фото — отдельное действие для статичного изображения.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(24)
            }
            .navigationTitle(wallpaper.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(isPresented: $share) {
                if let shareURL { ActivityView(items: [shareURL]) }
            }
            .alert("Применение обоев", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("ОК") { message = nil }
            } message: { Text(message ?? "") }
        }
    }
    private func title(_ state: String) -> String {
        state == "Lock" ? "Блок" : state == "Unlock" ? "Разблок" : "AOD"
    }
    private func openWallpaperSettings() {
        // Undocumented route: observed in public iOS Settings URL catalogs, not a public API.
        // A successful open does not prove that the Wallpaper pane was reached.
        guard let url = URL(string: "App-prefs:root=Wallpaper") else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { message = "Открой Настройки → Обои → Добавить новые обои → Фото." }
        }
    }
}
