import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PasscodeView: View {
    var onClose: (() -> Void)? = nil
    @StateObject private var studio = PasscodeStudio()
    @StateObject private var engine = PasscodeThemeEngine()
    @AppStorage("device.display.model") private var displayModel = ""
    @AppStorage("studio.language") private var language = "ru"
    @AppStorage("studio.customLanguage") private var customLanguage = "ru"
    @AppStorage("studio.bold") private var bold = false
    @State private var customResolution = false
    @State private var width = 1170
    @State private var height = 2532
    @State private var photoRequest: PhotoRequest?
    @State private var showLayers = false
    @State private var showCatalog = false
    @State private var importing = false
    @State private var share: ShareRequest?
    @State private var working = false
    @State private var loading = false
    @State private var message: String?
    @State private var confirmDelete = false
    @State private var confirmRestore = false
    @State private var askLanguage = false
    @State private var restored = false
    private struct PhotoRequest: Identifiable { let id = UUID(); let digit: String? }
    private struct ShareRequest: Identifiable { let id = UUID(); let url: URL }
    private var busy: Bool { working || loading || engine.isBusy }
    private var target: CGSize { customResolution ? CGSize(width: CGFloat(width), height: CGFloat(height)) : PasscodePhotoRenderer.wallpaperSize() }
    private var activeLanguage: String { StudioThemeArchive.normalizedLanguage(language == "custom" ? customLanguage : language) }
    private let languages = [("Русский (RU)", "ru"), ("Английский (EN)", "en"), ("Китайский (ZH)", "zh"), ("Испанский (ES)", "es"), ("Хинди (HI)", "hi"), ("Арабский (AR)", "ar"), ("Французский (FR)", "fr"), ("Бенгальский (BN)", "bn"), ("Португальский (PT)", "pt"), ("Урду (UR)", "ur")]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    catalogCard
                    if !studio.layers.isEmpty {
                        PanelSection(title: "УПРАВЛЕНИЕ СЛОЯМИ") {
                            Button { showLayers = true } label: {
                                HStack { Image(systemName: "square.3.layers.3d").foregroundStyle(.cyan); Text("Слои").foregroundStyle(.white); Spacer(); Text("\(studio.layers.count)").font(.caption).padding(6).background(.white.opacity(0.06), in: Capsule()); Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                            }.padding(.vertical, 7)
                        }
                    }
                    previewCard
                    actionsCard
                    Text("Tendies Maker · SwiftUI / UIKit").font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }.padding(16).padding(.bottom, 30)
            }.background(Color.black).navigationTitle("Кастомизация пароля").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if let onClose {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(action: onClose) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 38, height: 38).background(Color(white: 0.1), in: Circle()) }.disabled(busy)
                        }
                    }
                }
                .sheet(item: $photoRequest) { request in
                    PhotoPicker(onLoading: { loading = true }, onFailure: { loading = false; message = $0 }) { image in
                        loading = false; studio.add(image, digit: request.digit)
                    }
                }
                .sheet(isPresented: $showLayers) { layersSheet }
                .sheet(isPresented: $showCatalog) { catalogSheet }
                .sheet(item: $share) { ActivityView(items: [$0.url]) }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .archive, .item]) { result in
                    switch result {
                    case .success(let url): Task { await importTheme(url) }
                    case .failure(let error): message = error.localizedDescription
                    }
                }
                .alert("Tendies Maker", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("ОК") { message = nil }
                } message: { Text(message ?? "") }
                .alert("Код языка темы", isPresented: $askLanguage) {
                    TextField("Например: uk", text: $customLanguage).textInputAutocapitalization(.never)
                    Button("Сохранить") { customLanguage = StudioThemeArchive.normalizedLanguage(customLanguage) }
                    Button("Отмена", role: .cancel) { language = "ru" }
                } message: { Text("Код используется в именах PNG, а язык системных надписей выбирается в настройках iOS.") }
                .onChange(of: studio.storageError) { _, value in if let value { message = value } }
                .onChange(of: language) { _, value in if value == "custom" { askLanguage = true } }
                .confirmationDialog("Удалить все слои?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Удалить всё", role: .destructive) { studio.deleteAll() }
                }
                .confirmationDialog("Восстановить оригинальные системные файлы?", isPresented: $confirmRestore, titleVisibility: .visible) {
                    Button("Восстановить", role: .destructive) { engine.restore() }
                }
                .task {
                    guard !restored else { return }; restored = true
                    studio.restoreDraft(); engine.refreshBackupStats()
                }
        }
    }
    private var catalogCard: some View {
        PanelSection(title: "Каталог и ресурсы") {
            row("Каталог тем пароля", icon: "square.grid.2x2.fill", color: .blue, glyph: .passcodeCatalog) { showCatalog = true }
            Divider()
            row("Импорт темы .passthm", icon: "square.and.arrow.down.fill", color: .indigo, glyph: .importPasscode) { importing = true }
            Divider()
            row("Загрузить текущие из TelephonyUI", icon: "rectangle.portrait.and.arrow.right", color: .green, glyph: .loadPasscode) { Task { await loadCurrent() } }
            Divider()
            row("Добавить изображение", icon: "photo.badge.plus.fill", color: .cyan, glyph: .addPhoto) {
                photoRequest = PhotoRequest(digit: studio.snapshot.mode == .circles ? studio.selected?.digit ?? "1" : nil)
            }
            Divider()
            row(studio.snapshot.mode == .image ? "Перейти в режим кружков" : "Перейти в режим изображения", icon: "circle.grid.3x3.fill", color: .cyan, glyph: .keypad) { studio.switchMode() }
        }.disabled(busy)
    }
    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Интерактивное превью").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text(customResolution ? "Кастом" : (displayModel.isEmpty ? DeviceIdentity.detectedName : displayModel))
                    .font(.caption2.bold()).padding(.horizontal, 10).padding(.vertical, 5).background(Color(white: 0.13), in: Capsule())
            }
            LiquidGlassCard {
                VStack(spacing: 17) {
                    Toggle("Кастомное разрешение (res)", isOn: $customResolution).font(.subheadline.weight(.semibold))
                    if customResolution {
                        Stepper("Ширина: \(width) px", value: $width, in: 640...2048, step: 10)
                        Stepper("Высота: \(height) px", value: $height, in: 960...4096, step: 10)
                        Text("Размер PNG клавиш для экспорта и применения; системная геометрия клавиатуры не перемещается.").font(.caption).foregroundStyle(.secondary)
                    }
                    if !studio.layers.isEmpty {
                        Divider()
                        if studio.snapshot.mode == .image {
                            Toggle("Растянуть", isOn: Binding(get: { studio.snapshot.stretched }, set: { studio.checkpoint(); studio.snapshot.stretched = $0; studio.changed() }))
                        } else {
                            Toggle("Выключить обрезку", isOn: Binding(get: { studio.snapshot.unclip }, set: { studio.checkpoint(); studio.snapshot.unclip = $0; studio.changed() }))
                        }
                        Button {
                            if studio.snapshot.mode == .image { studio.slice() } else { studio.flattenToImage() }
                        } label: {
                            Label(studio.snapshot.mode == .image ? "Нарезать на кружочки" : "Превратить в изображение", systemImage: studio.snapshot.mode == .image ? "circle.grid.3x3.fill" : "rectangle.fill")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 7)
                        }.buttonStyle(.borderedProminent).tint(.cyan)
                    }
                    Divider()
                    StudioCanvas(studio: studio) { digit in photoRequest = PhotoRequest(digit: digit) }
                        .frame(maxWidth: 250).frame(maxWidth: .infinity).padding(.vertical, 6).allowsHitTesting(!busy)
                    if !studio.layers.isEmpty {
                        Divider()
                        Button { withAnimation(.easeInOut(duration: 0.2)) { studio.editing.toggle() } } label: {
                            HStack { Text("Редактировать").font(.headline); Spacer(); Image(systemName: studio.editing ? "chevron.down" : "chevron.right").font(.subheadline.bold()) }.foregroundStyle(.white).padding(.vertical, 5)
                        }
                        if studio.editing { inlineControls }
                    }
                }
            }.disabled(busy)
        }
    }
    private var inlineControls: some View {
        VStack(spacing: 18) {
            Divider()
            HStack {
                Text("Панель управления").font(.caption).foregroundStyle(.secondary)
                Spacer()
                let t = studio.selected?.transform ?? .identity
                Text(String(format: "X: %.0f Y: %.0f · %.2f× · %.0f°", t.x, t.y, t.scale, t.angle))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced)).padding(6).background(.white.opacity(0.07), in: Capsule())
            }
            StudioTrackpad(studio: studio).disabled(studio.selected == nil)
            HStack(spacing: 10) {
                Button { studio.undo() } label: { Image(systemName: "arrow.uturn.backward").frame(maxWidth: .infinity).padding(9) }.disabled(studio.undoCount == 0)
                Button { studio.redo() } label: { Image(systemName: "arrow.uturn.forward").frame(maxWidth: .infinity).padding(9) }.disabled(studio.redoCount == 0)
            }.buttonStyle(.bordered).tint(.gray)
            Divider()
            Toggle("Редактировать все слои", isOn: $studio.editAll)
            HStack { Text("Прозрачность"); Spacer(); Text("\(Int((studio.selected?.transform.opacity ?? 1) * 100))%").foregroundStyle(.secondary) }
            Slider(value: Binding(get: { studio.selected?.transform.opacity ?? 1 }, set: { studio.setOpacity($0) }), in: 0...1,
                onEditingChanged: { active in if active { studio.beginGesture() } else { studio.endGesture() } }).disabled(studio.selected == nil)
            Button { studio.resetTransform() } label: { Label("Сбросить калибровку", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity).padding(8) }.buttonStyle(.bordered).tint(.orange)
            Button(role: .destructive) { confirmDelete = true } label: { Label("Удалить всё", systemImage: "trash").frame(maxWidth: .infinity).padding(8) }.buttonStyle(.bordered)
        }
    }
    private var actionsCard: some View {
        PanelSection(title: "Действия") {
            Picker("Язык код-пароля", selection: $language) {
                ForEach(languages.indices, id: \.self) { i in Text(languages[i].0).tag(languages[i].1) }
                Text("Свой код…").tag("custom")
            }
            Divider()
            Toggle("Жирный шрифт", isOn: $bold)
            Text("Определяет набор файлов темы. Язык и вид системных подписей контролирует iOS.").font(.caption).foregroundStyle(.secondary)
            Divider()
            row("Применить код-пароль", icon: "paintpalette.fill", color: .blue) { Task { await applyKeys() } }.disabled(studio.layers.isEmpty || busy)
            Divider()
            row("Скомпилировать .passthm", icon: "shippingbox.fill", color: .purple) { Task { await exportTheme() } }.disabled(studio.layers.isEmpty || busy)
            if studio.snapshot.mode == .image, !studio.layers.isEmpty {
                Divider()
                row("Применить изображение как обои", icon: "photo.fill", color: .cyan) { Task { await applyBackground() } }.disabled(busy)
            }
            Divider()
            row("Восстановить оригинал системы", icon: "arrow.uturn.backward", color: .orange) { confirmRestore = true }.disabled(busy)
            if busy { ProgressView(loading ? "Загружаю изображение…" : "Подготавливаю…") }
            if engine.isBusy { ProgressView(value: engine.progress); Text(engine.statusLine).font(.caption).foregroundStyle(.secondary) }
            if let summary = engine.summary { Text(summary).font(.footnote).foregroundStyle(engine.errorMessage == nil ? Color.green : Color.orange) }
            if let error = engine.errorMessage { Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            if !engine.logLines.isEmpty { DisclosureGroup("Подробности") { Text(engine.logLines.joined(separator: "\n")).font(.system(size: 10, design: .monospaced)).textSelection(.enabled) } }
        }
    }
    private func row(_ title: String, icon: String, color: Color, glyph: ForgeActionKind? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let glyph {
                    ForgeActionIcon(kind: glyph)
                } else {
                    Image(systemName: icon).foregroundStyle(.white).frame(width: 34, height: 34)
                        .background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 9))
                }
                Text(title).foregroundStyle(color == .orange ? .orange : .white).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 7).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var layersSheet: some View {
        NavigationStack {
            List {
                ForEach(studio.layers.reversed()) { layer in
                    HStack {
                        Image(uiImage: layer.image).resizable().scaledToFit().frame(width: 48, height: 48)
                        VStack(alignment: .leading) {
                            Text(layer.digit.map { "Клавиша \($0)" } ?? "Изображение")
                            Text(layer.id == studio.snapshot.selected ? "Выбран" : "Нажми для выбора").font(.caption).foregroundStyle(.secondary)
                        }.onTapGesture { studio.select(layer.id); showLayers = false }
                        Spacer()
                        Menu {
                            Button("Выбрать") { studio.select(layer.id); showLayers = false }
                            Button(layer.hidden ? "Показать" : "Скрыть") { studio.toggleHidden(layer.id) }
                            Button("Дублировать") { studio.duplicate(layer.id) }
                            Button("Выше") { studio.move(layer.id, by: 1) }
                            Button("Ниже") { studio.move(layer.id, by: -1) }
                            Button("Удалить", role: .destructive) { studio.delete(layer.id) }
                        } label: { Image(systemName: "ellipsis.circle").font(.title2) }
                    }
                }
            }.navigationTitle("Слои").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showLayers = false } } }
        }
    }
    private var catalogSheet: some View {
        NavigationStack {
            List {
                Button("Пустая сетка кружков") { studio.deleteAll(); studio.snapshot.mode = .circles; studio.changed(); showCatalog = false }
                Button("Голубой градиент") { addGradient(.systemBlue, .systemTeal) }
                Button("Пурпурный градиент") { addGradient(.systemPurple, .systemPink) }
                Text("Встроенные заготовки. Свои темы можно загрузить через импорт .passthm.").font(.caption).foregroundStyle(.secondary)
            }.navigationTitle("Каталог тем").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showCatalog = false } } }
        }
    }
    private func addGradient(_ first: UIColor, _ second: UIColor) {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: StudioRenderer.canvas, format: format).image { c in
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [first.cgColor, second.cgColor] as CFArray, locations: [0, 1]) {
                c.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 915, y: 1148), options: [])
            }
        }
        studio.add(image, digit: nil); showCatalog = false
    }
    @MainActor private func applyKeys() async {
        guard !busy else { return }; working = true
        let snapshot = studio.snapshot; let size = target
        let pngs = await Task.detached(priority: .userInitiated) { StudioRenderer.keyPNGs(snapshot, screen: size) }.value
        working = false
        guard !pngs.isEmpty else { message = "Добавь изображение или фото кружка."; return }
        engine.applyKeyImages(pngs, screenSize: size, language: activeLanguage, bold: bold)
    }
    @MainActor private func exportTheme() async {
        guard !busy else { return }; working = true; defer { working = false }
        let snapshot = studio.snapshot; let size = target; let lang = activeLanguage; let bold = bold
        let result: URL? = await Task.detached(priority: .userInitiated) {
            try? StudioThemeArchive.export(StudioRenderer.keyPNGs(snapshot, screen: size), language: lang, bold: bold)
        }.value
        if let result { share = ShareRequest(url: result) } else { message = "Не удалось собрать тему." }
    }
    @MainActor private func importTheme(_ url: URL) async {
        guard !busy else { return }; working = true; defer { working = false }
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let keys = try await Task.detached(priority: .userInitiated) { try StudioThemeArchive.read(url) }.value
            studio.replaceWithKeys(keys)
        } catch { message = error.localizedDescription }
    }
    @MainActor private func loadCurrent() async {
        guard !busy else { return }; working = true; defer { working = false }
        let lang = activeLanguage
        do { let keys = try await Task.detached(priority: .userInitiated) { try PasscodeThemeEngine.loadCurrentKeyImages(language: lang) }.value; studio.replaceWithKeys(keys) }
        catch { message = error.localizedDescription }
    }
    @MainActor private func applyBackground() async {
        guard !busy else { return }; working = true; defer { working = false }
        let snapshot = studio.snapshot; let size = PasscodePhotoRenderer.wallpaperSize()
        let result = await Task.detached(priority: .userInitiated) { () -> PasscodeWallpaperInstallResult in
            guard let image = StudioRenderer.image(snapshot, size: StudioRenderer.canvas),
                  let png = PasscodePhotoRenderer.wallpaper(base: image, settings: PasscodePhotoSettings(fit: .fit), targetSize: size)?.pngData() else { return PasscodeWallpaperInstallResult() }
            return PasscodeWallpaperInstaller.install(lockPNG: png, pixelSize: size, name: "Tendies — фон код-пароля", onStep: { _ in })
        }.value
        message = result.installed ? "Фон добавлен. Выбери его в PosterBoard или Настройки → Обои." : (result.errorMessage ?? "Не удалось подготовить фон.")
    }
}
