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
            VStack(spacing: 0) {
                topBar
                canvasPreview
                    .padding(.top, 8)
                stateSwitcher
                Spacer(minLength: 8)
                bottomPanel
            }
        }
        .navigationBarBackButtonHidden(true)
        .sheet(isPresented: $showingAddMenu) {
            AddLayerMenu { kind in
                addLayer(kind: kind)
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingPhotoPicker) {
            PhotoPicker { image in
                assignPhoto(image, to: pendingPhotoTargetLayerID)
            }
        }
        .sheet(isPresented: $showingShareSheet) {
            if let exportedURL {
                ActivityView(items: [exportedURL])
            }
        }
        .fullScreenCover(isPresented: $showingLivePreview) {
            LivePreviewView(
                layers: project.layers,
                imagesProvider: { ImageStore.load(fileName: $0, in: project) },
                supportsAOD: project.enableAOD
            ) {
                showingLivePreview = false
            }
        }
        .alert("Не получилось экспортировать", isPresented: .constant(exportError != nil)) {
            Button("Ок") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .onChange(of: project) { _ in
            store.update(project)
        }
    }

    // MARK: - Верхняя панель

    private var topBar: some View {
        HStack {
            GlassIconButton(systemName: "chevron.left") { dismiss() }
            Spacer()
            TextField("Название", text: $project.name)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 180)
            Spacer()
            GlassIconButton(systemName: "eye.fill") {
                showingLivePreview = true
            }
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
                    layers: project.layers,
                    state: previewState,
                    imagesProvider: { ImageStore.load(fileName: $0, in: project) },
                    showClock: true,
                    timeText: currentTimeString
                )
                .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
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
        .frame(height: 420)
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
            .frame(maxHeight: 280)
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
        Button {
            selectedLayerID = layer.id
            bottomTab = .properties
        } label: {
            HStack {
                Image(systemName: layer.kind.systemIcon)
                    .foregroundStyle(.white)
                    .frame(width: 28)
                Text(layer.name)
                    .foregroundStyle(.white)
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
        }
        .buttonStyle(.plain)
    }

    private var propertiesTab: some View {
        ScrollView {
            if let layer = selectedLayer {
                LayerPropertiesPanel(
                    layer: binding(for: layer.id),
                    isRemovingBackground: isRemovingBackground,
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

                Text(".tendies — готовые обои для PostBoard. .tendmake — редактируемая копия проекта для переноса или бэкапа.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Действия

    private func binding(for id: UUID) -> Binding<WallpaperLayer> {
        guard let index = project.layers.firstIndex(where: { $0.id == id }) else {
            return .constant(WallpaperLayer.makeDefault(kind: .shape))
        }
        return $project.layers[index]
    }

    private func addLayer(kind: LayerKind) {
        let layer = WallpaperLayer.makeDefault(kind: kind)
        project.layers.append(layer)
        selectedLayerID = layer.id
        showingAddMenu = false
        bottomTab = .properties
        if kind == .photo {
            pendingPhotoTargetLayerID = layer.id
            showingPhotoPicker = true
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
        guard let layerID, let index = project.layers.firstIndex(where: { $0.id == layerID }) else { return }
        guard let fileName = ImageStore.save(image, in: project) else { return }
        project.layers[index].photo?.fileName = fileName
    }

    private func removeBackground(for layerID: UUID) {
        guard let index = project.layers.firstIndex(where: { $0.id == layerID }),
              let fileName = project.layers[index].photo?.fileName,
              let image = ImageStore.load(fileName: fileName, in: project) else { return }

        isRemovingBackground = true
        DispatchQueue.global(qos: .userInitiated).async {
            let processed = BackgroundRemover.removeBackground(from: image)
            DispatchQueue.main.async {
                isRemovingBackground = false
                guard let processed, let newFileName = ImageStore.save(processed, in: project) else { return }
                project.layers[index].photo?.fileName = newFileName
                project.layers[index].photo?.backgroundRemoved = true
            }
        }
    }

    private func export() {
        guard let result = TendiesExporter.exportTendies(project: project, screenSize: canvasSize) else {
            exportError = "Не удалось собрать .tendies. Проверь, что есть хотя бы один видимый слой."
            return
        }
        exportedURL = result.fileURL
        showingShareSheet = true
    }

    private func exportProjectFile() {
        guard let result = TendiesExporter.exportProjectFile(project: project) else {
            exportError = "Не удалось сохранить .tendmake."
            return
        }
        exportedURL = result.fileURL
        showingShareSheet = true
    }
}

private struct BackgroundGradient: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.07, green: 0.05, blue: 0.14), Color(red: 0.02, green: 0.02, blue: 0.05)],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
