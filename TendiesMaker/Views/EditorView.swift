import SwiftUI

enum BottomTab: String, CaseIterable {
    case layers = "Слои", properties = "Свойства", states = "Состояния", project = "Проект"

    var icon: String {
        switch self {
        case .layers: return "square.3.layers.3d"
        case .properties: return "slider.horizontal.3"
        case .states: return "rectangle.on.rectangle"
        case .project: return "square.and.arrow.up"
        }
    }
}

struct EditorView: View {
    let projectID: UUID
    @ObservedObject var store: ProjectsStore
    @Environment(\.dismiss) private var dismiss

    @State private var project: WallpaperProject
    @State private var previewState: PreviewState = .locked
    @State private var bottomTab: BottomTab = .layers
    @State private var selectedLayerID: UUID?
    @State private var showingAddMenu = false
    @State private var showingPhotoPicker = false
    @State private var showingShareSheet = false
    @State private var showingLivePreview = false
    @State private var exportedURL: URL?
    @State private var exportError: String?
    @State private var pendingPhotoTargetLayerID: UUID?
    @State private var isRemovingBackground = false
    @State private var isLoadingPhoto = false
    @State private var photoRequestID: UUID?
    @State private var pickPhotoAfterMenu = false
    @State private var pickVideoAfterMenu = false
    @State private var showingVideoPicker = false
    @State private var isPlaying = true
    @State private var history: [WallpaperProject] = []
    @State private var future: [WallpaperProject] = []
    @State private var navigatingHistory = false
    @State private var lastHistoryTime: TimeInterval = 0
    @State private var savedWallpaper: SavedWallpaper?
    @State private var isCapturing = false
    @State private var wallpaperMessage: String?
    @State private var wallpaperStatus = ""
    @State private var posterInstalled = false
    @EnvironmentObject private var collection: WallpaperCollectionStore

    private let canvasSize = CGSize(width: 1179, height: 2556) // iPhone 14/15 Pro

    init(projectID: UUID, store: ProjectsStore) {
        self.projectID = projectID
        self.store = store
        let initial = store.projects.first { $0.id == projectID } ?? WallpaperProject()
        _project = State(initialValue: initial)
    }

    private var selectedLayer: WallpaperLayer? {
        project.layers.first { $0.id == selectedLayerID }
    }

    var body: some View {
        ZStack {
            BackgroundGradient()
            GeometryReader { geo in
            VStack(spacing: 0) {
                topBar
                canvasPreview
                    .frame(height: max(170, geo.size.height * 0.43))
                    .padding(.top, 8)
                stateSwitcher
                Spacer(minLength: 8)
                bottomPanel
            }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar, .tabBar)
        .sheet(isPresented: $showingAddMenu, onDismiss: {
            if pickPhotoAfterMenu { pickPhotoAfterMenu = false; showingPhotoPicker = true }
            if pickVideoAfterMenu { pickVideoAfterMenu = false; showingVideoPicker = true }
        }) {
            AddLayerMenu { kind in
                addLayer(kind: kind)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showingPhotoPicker) {
            PhotoPicker(onLoading: { isLoadingPhoto = true }, onFailure: { isLoadingPhoto = false; exportError = $0 }) { image in
                assignPhoto(image, to: pendingPhotoTargetLayerID)
            }
        }
        .sheet(isPresented: $showingVideoPicker) {
            VideoPicker { result in
                switch result {
                case .success(let url): assignVideo(url, to: pendingPhotoTargetLayerID)
                case .failure(let error): exportError = error.localizedDescription
                }
            }
        }
        .sheet(item: $savedWallpaper) { WallpaperApplySheet(wallpaper: $0) }
        .sheet(isPresented: $showingShareSheet) {
            if let exportedURL {
                ActivityView(items: [exportedURL])
            }
        }
        .fullScreenCover(isPresented: $showingLivePreview) {
            LivePreviewView(
                layers: project.previewLayers,
                imagesProvider: { ImageStore.load(fileName: $0, in: project) },
                supportsAOD: project.enableAOD,
                mediaDirectory: project.folderURL,
                initialState: previewState
            ) {
                showingLivePreview = false
            }
        }
        .alert(posterInstalled ? "Обои добавлены" : "PosterBoard", isPresented: Binding(
            get: { wallpaperMessage != nil }, set: { if !$0 { wallpaperMessage = nil } }
        )) { Button("ОК") { wallpaperMessage = nil } } message: { Text(wallpaperMessage ?? "") }
        .alert("Не удалось выполнить действие", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("Ок") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .onChange(of: project) { old, _ in
            if navigatingHistory {
                navigatingHistory = false
            } else {
                let now = Date.timeIntervalSinceReferenceDate
                if now - lastHistoryTime > 0.4 {
                    history.append(old)
                    if history.count > 50 { history.removeFirst() }
                    lastHistoryTime = now
                }
                future = []
            }
            store.update(project)
        }
        .onDisappear { store.update(project); store.flush() }
    }

    // MARK: - Верхняя панель

    private var topBar: some View {
        HStack {
            GlassIconButton(systemName: "chevron.left") { dismiss() }
            GlassIconButton(systemName: "plus") { showingAddMenu = true }
            Spacer()
            GlassIconButton(systemName: "arrow.uturn.backward") { undo() }.disabled(history.isEmpty)
            GlassIconButton(systemName: "arrow.uturn.forward") { redo() }.disabled(future.isEmpty)
            GlassIconButton(systemName: "eye.fill") {
                showingLivePreview = true
            }
            Menu {
                Button("Применить обои", systemImage: "photo.badge.checkmark") { captureWallpaper() }
                    .disabled(project.layers.isEmpty)
                Button("Экспортировать .tendies", systemImage: "square.and.arrow.up") { export() }
                Button("Сохранить проект", systemImage: "doc") { exportProjectFile() }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2).frame(width: 40, height: 44)
            }.disabled(isCapturing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    // MARK: - Канвас-превью

    private var canvasPreview: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / canvasSize.width, geo.size.height / canvasSize.height)
            ZStack {
                RoundedRectangle(cornerRadius: 46, style: .continuous)
                    .fill(Color.black)
                LayerStackView(
                    layers: project.previewLayers,
                    state: previewState,
                    imagesProvider: { ImageStore.load(fileName: $0, in: project) },
                    showClock: true,
                    timeText: currentTimeString,
                    isPlaying: isPlaying,
                    mediaDirectory: project.folderURL
                )
                .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
                if let layer = selectedLayer, layer.isVisible(in: previewState),
                   previewState != .locked || project.showOnLockScreen {
                    LayerSelectionOverlay(layer: binding(for: layer.id),
                        canvasSize: CGSize(width: canvasSize.width * scale, height: canvasSize.height * scale))
                }
                if isLoadingPhoto || isRemovingBackground || isCapturing {
                    ProgressView().padding(16).background(.ultraThinMaterial, in: Capsule())
                }
            }
            .frame(width: canvasSize.width * scale, height: canvasSize.height * scale)
            .overlay(
                RoundedRectangle(cornerRadius: 46, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 4
                    )
            )
            .shadow(color: .black.opacity(0.5), radius: 30, y: 15)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .padding(.horizontal, 30)
    }

    private var currentTimeString: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }

    // MARK: - Переключатель состояния (Блок/Разблок/AOD)

    private var stateSwitcher: some View {
        HStack(spacing: 8) {
            ForEach(PreviewState.allCases, id: \.self) { state in
                Button {
                    withAnimation(.spring(response: 0.3)) { previewState = state }
                } label: {
                    Text(state.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(previewState == state ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            Capsule().fill(previewState == state ? Color.white : Color.white.opacity(0.12))
                        )
                }
            }
            GlassIconButton(systemName: isPlaying ? "pause.fill" : "play.fill", isActive: isPlaying) { isPlaying.toggle() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    // MARK: - Нижняя панель (вкладки)

    private var bottomPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(BottomTab.allCases, id: \.self) { tab in
                    Button {
                        bottomTab = tab
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 16, weight: .semibold))
                            Text(tab.rawValue).font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(bottomTab == tab ? .white : .white.opacity(0.5))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(bottomTab == tab ? Color.white.opacity(0.15) : Color.clear)
                        )
                    }
                }
            }
            .padding(.horizontal, 16)

            Group {
                switch bottomTab {
                case .layers: layersTab
                case .properties: propertiesTab
                case .states: statesTab
                case .project: projectTab
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.top, 10)
        .padding(.bottom, 24)
        .background(
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var layersTab: some View {
        ScrollView {
            VStack(spacing: 10) {
                Button {
                    showingAddMenu = true
                } label: {
                    Label("Добавить слой", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white.opacity(0.2))

                if project.layers.isEmpty {
                    Text("Слоёв нет")
                        .foregroundStyle(.secondary)
                        .padding(.top, 20)
                } else {
                    ForEach(project.layers) { layer in
                        layerRow(layer)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func layerRow(_ layer: WallpaperLayer) -> some View {
            HStack {
                Image(systemName: layer.kind.systemIcon)
                    .foregroundStyle(.white)
                    .frame(width: 28)
                Text(layer.name)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedLayerID = layer.id; bottomTab = .properties }
                Spacer()
                Button {
                    toggleVisibility(layer)
                } label: {
                    Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                        .foregroundStyle(.white.opacity(0.7))
                }
                Button(role: .destructive) {
                    deleteLayer(layer)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red.opacity(0.8))
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selectedLayerID == layer.id ? Color.white.opacity(0.18) : Color.white.opacity(0.06))
            )
        .buttonStyle(.plain)
        .contextMenu {
            Button("Дублировать", systemImage: "plus.square.on.square") { duplicateLayer(layer) }
            Button("Выше", systemImage: "arrow.up") { moveLayer(layer, by: 1) }
            Button("Ниже", systemImage: "arrow.down") { moveLayer(layer, by: -1) }
        }
    }

    private var propertiesTab: some View {
        ScrollView {
            if let layer = selectedLayer {
                LayerPropertiesPanel(
                    layer: binding(for: layer.id),
                    isRemovingBackground: isRemovingBackground,
                    onPickVideo: {
                        pendingPhotoTargetLayerID = layer.id
                        showingVideoPicker = true
                    },
                    onPickPhoto: {
                        pendingPhotoTargetLayerID = layer.id
                        showingPhotoPicker = true
                    },
                    onRemoveBackground: {
                        removeBackground(for: layer.id)
                    }
                )
                .padding(.horizontal, 20)
            } else {
                Text("Выбери слой во вкладке «Слои»")
                    .foregroundStyle(.secondary)
                    .padding(.top, 30)
            }
        }
    }

    private var statesTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Toggle("Показывать на заблокированном экране", isOn: $project.showOnLockScreen)
                Toggle("Поддержка AOD (Always-On Display)", isOn: $project.enableAOD)
                Text("Переключай вкладки «Блок / Разблок / AOD» выше канваса, чтобы увидеть общий вид. Какие именно слои показывать в каждом состоянии — настраивается в «Свойства» выбранного слоя (переключатели «Показывать: …»).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .tint(.white)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
        }
    }

    private var projectTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                TextField("Название проекта", text: $project.name).textFieldStyle(.roundedBorder)
                Button { captureWallpaper() } label: {
                    Label(isCapturing ? "Подготавливаю…" : "Применить обои", systemImage: "photo.badge.checkmark")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                }.buttonStyle(.borderedProminent).disabled(project.layers.isEmpty || isCapturing)
                if isCapturing { Text(wallpaperStatus).font(.caption).foregroundStyle(.secondary) }
                Button("Сохранить в коллекцию", systemImage: "square.stack.3d.up") { saveToCollection() }
                    .disabled(project.layers.isEmpty || isCapturing)
                Button {
                    export()
                } label: {
                    Label("Экспортировать .tendies", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor)
                .disabled(project.layers.isEmpty)

                Button {
                    exportProjectFile()
                } label: {
                    Label("Сохранить как .tendmake", systemImage: "doc.badge.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.6))

                Text("«Применить обои» добавляет созданные обои в PosterBoard и открывает его галерею. Там выбери проект по названию. Снег и другие частицы передаются как циклическая анимация. В AOD и при энергосбережении воспроизведением управляет iOS. Копия остаётся в коллекции.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Действия

    private func binding(for id: UUID) -> Binding<WallpaperLayer> {
        Binding(get: { project.layers.first { $0.id == id } ?? WallpaperLayer.makeDefault(kind: .shape) },
                set: { updated in
                    guard let index = project.layers.firstIndex(where: { $0.id == id }) else { return }
                    project.layers[index] = updated
                })
    }

    private func addLayer(kind: LayerKind) {
        var layer = WallpaperLayer.makeDefault(kind: kind)
        if kind == .photo || kind == .video {
            layer.showOnLocked = previewState == .locked
            layer.showOnUnlocked = previewState == .unlocked
            layer.showOnAOD = previewState == .aod
        }
        project.layers.append(layer)
        selectedLayerID = layer.id
        showingAddMenu = false
        bottomTab = .properties
        if kind == .photo {
            pendingPhotoTargetLayerID = layer.id
            pickPhotoAfterMenu = true
        } else if kind == .video {
            pendingPhotoTargetLayerID = layer.id
            pickVideoAfterMenu = true
        }
    }

    private func toggleVisibility(_ layer: WallpaperLayer) {
        guard let index = project.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        project.layers[index].isVisible.toggle()
    }

    private func deleteLayer(_ layer: WallpaperLayer) {
        project.layers.removeAll { $0.id == layer.id }
        if selectedLayerID == layer.id { selectedLayerID = nil }
    }

    private func assignPhoto(_ image: UIImage, to layerID: UUID?) {
        guard let layerID else { return }
        let snapshot = project
        let request = UUID()
        photoRequestID = request
        isLoadingPhoto = true
        DispatchQueue.global(qos: .userInitiated).async {
            let fileName = ImageStore.save(image, in: snapshot)
            DispatchQueue.main.async {
                guard photoRequestID == request else { return }
                isLoadingPhoto = false
                guard let index = project.layers.firstIndex(where: { $0.id == layerID }) else { return }
                guard let fileName else { exportError = "Не удалось сохранить фото."; return }
                project.layers[index].photo?.fileName = fileName
                project.layers[index].photo?.backgroundRemoved = false
            }
        }
    }

    private func removeBackground(for layerID: UUID) {
        guard let index = project.layers.firstIndex(where: { $0.id == layerID }),
              let fileName = project.layers[index].photo?.fileName,
              let image = ImageStore.load(fileName: fileName, in: project) else { return }

        isRemovingBackground = true
        let snapshot = project
        DispatchQueue.global(qos: .userInitiated).async {
            let processed = BackgroundRemover.removeBackground(from: image)
            let newFileName = processed.flatMap { ImageStore.save($0, in: snapshot) }
            DispatchQueue.main.async {
                isRemovingBackground = false
                guard let index = project.layers.firstIndex(where: { $0.id == layerID }),
                      project.layers[index].photo?.fileName == fileName else { return }
                guard let newFileName else { exportError = "Не удалось выделить человека на фото."; return }
                project.layers[index].photo?.fileName = newFileName
                project.layers[index].photo?.backgroundRemoved = true
            }
        }
    }

    private func export() {
        guard !isCapturing, !project.layers.isEmpty else { return }
        isCapturing = true
        wallpaperStatus = "Собираю .tendies…"
        let snapshot = project
        Task { @MainActor in
            defer { isCapturing = false }
            do {
                let captured = try await collection.capture(snapshot, includeMotion: true) { value in
                    wallpaperStatus = "Собираю анимацию: \(Int(value * 100))%"
                }
                let file = try await Task.detached(priority: .userInitiated) { try ProjectWallpaperApplication.export(captured) }.value
                exportedURL = file; showingShareSheet = true
            } catch { exportError = error.localizedDescription }
        }
    }

    private func exportProjectFile() {
        guard let result = TendiesExporter.exportProjectFile(project: project) else {
            exportError = "Не удалось сохранить .tendmake."
            return
        }
        exportedURL = result.fileURL
        showingShareSheet = true
    }

    private func captureWallpaper() {
        guard !isCapturing else { return }
        isCapturing = true
        wallpaperStatus = "Сохраняю созданные обои…"
        posterInstalled = false
        let snapshot = project
        Task { @MainActor in
            defer { isCapturing = false }
            do {
                let captured = try await collection.capture(snapshot, includeMotion: true) { progress in
                    wallpaperStatus = "Собираю анимацию: \(Int(progress * 100))%"
                }
                wallpaperStatus = "Добавляю в PosterBoard…"
                let result = await Task.detached(priority: .userInitiated) {
                    ProjectWallpaperApplication.install(captured)
                }.value
                posterInstalled = result.installed
                if result.installed {
                    wallpaperMessage = result.posterOpened
                        ? "В PosterBoard выбери «\(captured.name)» (для снега — вариант «· анимация»). Обои добавлены в галерею; их выбор подтверждается там."
                        : "Обои «\(captured.name)» добавлены. Открой Настройки → Обои и выбери их в галерее. PosterBoard автоматически открыть не удалось."
                } else {
                    wallpaperMessage = (result.errorMessage ?? "Не удалось добавить обои в PosterBoard.")
                        + " Копия проекта сохранена в коллекции."
                }
            } catch { exportError = error.localizedDescription }
        }
    }

    private func saveToCollection() {
        guard !isCapturing else { return }
        isCapturing = true
        wallpaperStatus = "Сохраняю в коллекцию…"
        let snapshot = project
        Task { @MainActor in
            defer { isCapturing = false }
            do { savedWallpaper = try await collection.capture(snapshot) }
            catch { exportError = error.localizedDescription }
        }
    }

    private func undo() {
        guard let previous = history.popLast() else { return }
        future.append(project); navigatingHistory = true; project = previous
    }
    private func redo() {
        guard let next = future.popLast() else { return }
        history.append(project); navigatingHistory = true; project = next
    }
    private func duplicateLayer(_ layer: WallpaperLayer) {
        var copy = layer
        copy.id = UUID(); copy.name += " (копия)"
        project.layers.append(copy); selectedLayerID = copy.id
    }
    private func moveLayer(_ layer: WallpaperLayer, by delta: Int) {
        guard let index = project.layers.firstIndex(where: { $0.id == layer.id }),
              project.layers.indices.contains(index + delta) else { return }
        project.layers.swapAt(index, index + delta)
    }

    private func assignVideo(_ url: URL, to layerID: UUID?) {
        guard let layerID else { return }
        isLoadingPhoto = true
        let snapshot = project
        Task {
            do {
                let saved = try await ProjectVideo.importVideo(url, project: snapshot)
                if let index = project.layers.firstIndex(where: { $0.id == layerID }) { project.layers[index].video = saved }
            } catch { exportError = error.localizedDescription }
            try? FileManager.default.removeItem(at: url)
            isLoadingPhoto = false
        }
    }
}

private struct BackgroundGradient: View {
    @EnvironmentObject private var settings: AppSettings
    var body: some View {
        LinearGradient(
            colors: [settings.accent.opacity(0.08), .black],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
