import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: ProjectsStore
    @EnvironmentObject private var collection: WallpaperCollectionStore
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var importing = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            ZStack {
                MenuBackground()
                ScrollView {
                    VStack(spacing: 28) {
                        PanelSection(title: "Ваш стиль") {
                            NavigationLink { AppearanceSettingsView() } label: {
                                settingsRow("Оформление", icon: "paintbrush.pointed.fill")
                            }
                        }
                        PanelSection(title: "Обои") {
                            Button { importing = true } label: {
                                settingsRow("Импортировать .tendies", icon: "square.and.arrow.down")
                            }
                            Divider()
                            NavigationLink { RecentlyDeletedView(store: store) } label: {
                                settingsRow("Недавно удалённые", icon: "trash")
                            }
                        }
                        PanelSection(title: "Немного магии") {
                            NavigationLink { PetSettingsView() } label: {
                                settingsRow("Питомцы", icon: "sparkles")
                            }
                        }
                        Text("Создавай свои миры — слой за слоем.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.padding(20)
                }
            }
            .navigationTitle("Настройки")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    try collection.importPackage(url)
                } catch { self.error = error.localizedDescription }
            }
            .alert("Импорт", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("ОК") { error = nil }
            } message: { Text(error ?? "") }
            .onChange(of: lock.locked) { _, locked in
                if locked { importing = false }
            }
        }
    }

    private func settingsRow(_ title: String, icon: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 28)
            Text(title).foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }.padding(.vertical, 10).contentShape(Rectangle())
    }
}

struct AppearanceSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var pickPhoto = false
    @State private var pickVideo = false
    @State private var draw = false
    @State private var busy = false
    @State private var error: String?
    private let colors = ["#0A84FF", "#5E5CE6", "#BF5AF2", "#FF375F", "#FF453A",
                          "#FF9F0A", "#FFD60A", "#30D158", "#64D2FF", "#98989D"]
    var body: some View {
        ZStack {
            MenuBackground()
            ScrollView {
                VStack(spacing: 28) {
                    PanelSection(title: "Акцентный цвет") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 16) {
                            ForEach(colors, id: \.self) { hex in
                                Button { settings.accentHex = hex } label: {
                                    Circle().fill(Color(hex: hex)).frame(width: 44, height: 44)
                                        .overlay {
                                            if settings.accentHex == hex {
                                                Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
                                            }
                                        }
                                        .overlay(Circle().stroke(.white.opacity(settings.accentHex == hex ? 1 : 0), lineWidth: 2).padding(-4))
                                }.accessibilityLabel(hex)
                            }
                        }.padding(.vertical, 8)
                        Divider()
                        ColorPicker("Свой цвет", selection: Binding(
                            get: { settings.accent }, set: { settings.accentHex = $0.hexString }
                        ), supportsOpacity: false)
                    }
                    PanelSection(title: "Фон главного меню") {
                        Button { pickPhoto = true } label: { Label("Фото из галереи", systemImage: "photo") }
                        Divider()
                        Button { pickVideo = true } label: { Label("Видео из галереи · до 6 с", systemImage: "video") }
                        if !settings.backgroundName.isEmpty {
                            Divider()
                            Button("Убрать фон", role: .destructive) { settings.backgroundName = "" }
                        }
                        if busy { ProgressView("Подготавливаю фон…") }
                    }.disabled(busy)
                    PanelSection(title: "Рисунок") {
                        Button { draw = true } label: { Label("Рисовать в главном меню", systemImage: "paintbrush.pointed") }
                    }
                }.padding(20)
            }
        }
        .navigationTitle("Оформление").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $pickPhoto) {
            PhotoPicker { image in
                busy = true
                DispatchQueue.global(qos: .userInitiated).async {
                    let name = UUID().uuidString + ".png"
                    do {
                        try FileManager.default.createDirectory(at: AppSettings.mediaDirectory, withIntermediateDirectories: true)
                        guard let data = image.pngData() else { throw MediaError.encoding }
                        try data.write(to: AppSettings.mediaDirectory.appendingPathComponent(name), options: .atomic)
                        DispatchQueue.main.async { settings.backgroundIsVideo = false; settings.backgroundName = name; busy = false }
                    } catch { DispatchQueue.main.async { self.error = error.localizedDescription; busy = false } }
                }
            }
        }
        .sheet(isPresented: $pickVideo) {
            VideoPicker { result in
                switch result {
                case .failure(let failure): error = failure.localizedDescription
                case .success(let url):
                    busy = true
                    Task {
                        do {
                            let name = try await MenuMedia.saveVideo(from: url)
                            settings.backgroundIsVideo = true
                            settings.backgroundName = name
                        } catch { self.error = error.localizedDescription }
                        try? FileManager.default.removeItem(at: url)
                        busy = false
                    }
                }
            }
        }
        .sheet(isPresented: $draw) { MenuDrawingView() }
        .alert("Не удалось изменить фон", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("ОК") { error = nil }
        } message: { Text(error ?? "") }
        .onChange(of: lock.locked) { _, locked in
            if locked {
                pickPhoto = false
                pickVideo = false
                draw = false
            }
        }
    }
}

struct PetSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    var body: some View {
        ZStack {
            MenuBackground()
            ScrollView {
                VStack(spacing: 28) {
                    PanelSection(title: "Твой маленький спутник") {
                        HStack(spacing: 20) {
                            if let image = GhostArtwork.image {
                                Image(uiImage: image).resizable().interpolation(.none).scaledToFit().frame(width: 70, height: 80)
                            } else {
                                Text("Рисунок питомца не найден в сборке").font(.caption).foregroundStyle(.red)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Призрак").font(.title2.bold())
                                Text("Из твоего первого фото").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                        }
                        Divider()
                        Toggle("Показывать питомца", isOn: $settings.petEnabled)
                            .disabled(GhostArtwork.image == nil)
                    }
                    PanelSection(title: "Движение") {
                        Toggle("Гравитация и наклон", isOn: $settings.petGravity)
                        GlassSlider(title: "Размер", value: $settings.petSize, range: 48...120) { String(format: "%.0f", $0) }
                    }
                    Text("Перетащи призрака и отпусти — он полетит и отскочит от края. Нажми на него, чтобы он подпрыгнул. С гравитацией он прыгает сам, реагирует на наклон и встряхивание телефона. Питомец живёт внутри приложения.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(20)
            }
        }.navigationTitle("Питомцы").navigationBarTitleDisplayMode(.inline)
    }
}

struct MenuDrawingView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var drawing = BrushLayerData()
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    ColorPicker("Цвет", selection: Binding(get: { Color(hex: drawing.strokeColorHex) },
                        set: { drawing.strokeColorHex = $0.hexString }), supportsOpacity: false)
                    Button("Отменить штрих") { if !drawing.strokes.isEmpty { drawing.strokes.removeLast() } }
                }
                Slider(value: $drawing.lineWidth, in: 1...30)
                GeometryReader { geo in
                    BrushDrawingCanvas(data: $drawing, canvasSize: geo.size)
                        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 24))
                }
                Button("Очистить", role: .destructive) { drawing.strokes = [] }
            }.padding(20)
                .navigationTitle("Рисунок меню").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { settings.drawing = drawing; dismiss() }
                    }
                }
        }.onAppear { drawing = settings.drawing }
    }
}

struct RecentlyDeletedView: View {
    @ObservedObject var store: ProjectsStore
    @EnvironmentObject private var lock: PasscodeLockController
    @State private var deleting: WallpaperProject?
    var body: some View {
        List {
            if store.deletedProjects.isEmpty { Text("Удалённых проектов нет").foregroundStyle(.secondary) }
            ForEach(store.deletedProjects) { project in
                VStack(alignment: .leading, spacing: 10) {
                    Text(project.name).font(.headline)
                    HStack {
                        Button("Восстановить") { store.restore(project) }.buttonStyle(.bordered)
                        Spacer()
                        Button("Удалить навсегда", role: .destructive) { deleting = project }.buttonStyle(.borderless)
                    }
                }.padding(.vertical, 6)
            }
        }
        .navigationTitle("Недавно удалённые").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Удалить проект без возможности восстановления?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            if let project = deleting {
                Button("Удалить навсегда", role: .destructive) { store.permanentlyDelete(project); deleting = nil }
            }
        }
        .onChange(of: lock.locked) { _, locked in
            if locked { deleting = nil }
        }
    }
}

extension Color {
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
