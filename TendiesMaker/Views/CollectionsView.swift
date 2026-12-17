import SwiftUI

struct CollectionsView: View {
    @EnvironmentObject private var collection: WallpaperCollectionStore
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var selected: SavedWallpaper?
    @State private var error: String?
    @State private var deleting: SavedWallpaper?
    var body: some View {
        NavigationStack {
            ZStack {
                MenuBackground()
                if collection.wallpapers.isEmpty {
                    ContentUnavailableView("Здесь будут твои обои", systemImage: "square.grid.3x3",
                        description: Text("Открой проект и нажми «Применить обои» или «В коллекцию»."))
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
            }.navigationTitle("Коллекции")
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
                .onChange(of: lock.locked) { _, locked in
                    if locked {
                        selected = nil
                        deleting = nil
                        error = nil
                    }
                }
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
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    CollectionThumbnail(wallpaper: wallpaper, state: state)
                        .frame(width: 180, height: 390).clipShape(RoundedRectangle(cornerRadius: 28))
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
                        Text("Это импортированный .tendies. Передай его приложению, которое поддерживает такой формат.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button { share = true } label: { Label("Поделиться файлом", systemImage: "square.and.arrow.up") }
                    Text("Коллекции в этом приложении сохраняются автоматически. В системную галерею iOS обои добавляются после подтверждения в настройках.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(24)
            }
            .navigationTitle(wallpaper.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(isPresented: $share) {
                ActivityView(items: [wallpaper.packageName.map { wallpaper.folderURL.appendingPathComponent($0) } ?? wallpaper.imageURL(state)])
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
