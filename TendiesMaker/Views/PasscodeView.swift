import SwiftUI
import UIKit

struct PasscodeView: View {
    @StateObject private var engine = PasscodeThemeEngine()
    @AppStorage("device.display.model") private var displayModel = ""
    @AppStorage("passcode.preview.bold") private var bold = false
    @AppStorage("passcode.preview.language") private var language = "ru"
    @State private var keys: [String: PasscodeArtwork] = [:]
    @State private var background: PasscodeArtwork?
    @State private var previewKeys: [String: UIImage] = [:]
    @State private var previewBackground: UIImage?
    @State private var revision = 0
    @State private var loaded = false
    @State private var rendering = false
    @State private var working = false
    @State private var loadingPhoto = false
    @State private var selected = "1"
    @State private var guides = true
    @State private var customResolution = false
    @State private var exportWidth = 1170
    @State private var exportHeight = 2532
    @State private var message: String?
    @State private var photoRequest: PhotoRequest?
    @State private var crop: CropRequest?
    @State private var queuedCrop: CropRequest?
    @State private var pickerOpen = false
    @State private var share: ShareRequest?
    @State private var confirmRestore = false
    private static let draftQueue = DispatchQueue(label: "com.tendiesmaker.passcode-draft")
    private struct PhotoRequest: Identifiable { let id = UUID(); let digit: String? }
    private struct CropRequest: Identifiable { let id = UUID(); let digit: String?; let artwork: PasscodeArtwork }
    private struct ShareRequest: Identifiable { let id = UUID(); let url: URL }
    private var busy: Bool { working || engine.isBusy || loadingPhoto }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    intro
                    previewCard
                    backgroundCard
                    keyCard
                    settingsCard
                    actionsCard
                    Text("Tendies Maker · оформление экрана код-пароля")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                    Text("hotd0g / GPL-3.0 · swiss-knife / AGPL-3.0 · PosterLab / MIT. Лицензии сохранены в исходниках.")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(16).padding(.bottom, 30)
            }
            .background(Color.black)
            .navigationTitle("Кастомизация пароля").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $photoRequest, onDismiss: {
                pickerOpen = false
                if let pending = queuedCrop { crop = pending; queuedCrop = nil }
            }) { request in
                PhotoPicker(onLoading: { loadingPhoto = true }, onFailure: {
                    loadingPhoto = false; message = $0
                }) { image in
                    loadingPhoto = false
                    let next = CropRequest(digit: request.digit, artwork: PasscodeArtwork(image: image))
                    if pickerOpen { queuedCrop = next } else { crop = next }
                }
            }
            .sheet(item: $crop) { request in
                PasscodeCropEditor(image: request.artwork.image, digit: request.digit,
                    background: previewBackground, keys: previewKeys, initial: request.artwork.settings) { artwork in
                    if let digit = request.digit { keys[digit] = artwork; selected = digit }
                    else { background = artwork }
                    changed()
                }
            }
            .sheet(item: $share) { ActivityView(items: [$0.url]) }
            .alert("Tendies Maker", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("ОК") { message = nil }
            } message: { Text(message ?? "") }
            .confirmationDialog("Восстановить оригиналы?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Восстановить системные клавиши", role: .destructive) { engine.restore() }
            } message: { Text("Используется сохранённая резервная копия. Черновик твоего оформления останется в приложении.") }
            .task {
                guard !loaded else { return }
                loaded = true
                let draft = PasscodeDraftStore.load()
                keys = draft.keys; background = draft.background; revision += 1
                engine.refreshBackupStats()
            }
            .task(id: revision) { await updatePreview() }
        }
    }

    private var intro: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.square.stack.fill").font(.title2).foregroundStyle(.cyan)
                .frame(width: 50, height: 50).background(.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text("Твой экран. Твои фотографии.").font(.headline)
                Text("Целый фон и отдельное фото для каждой клавиши").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.top, 8)
    }
    private var previewCard: some View {
        LiquidGlassCard {
            VStack(spacing: 16) {
                HStack {
                    Text("Интерактивное превью").font(.headline)
                    Spacer()
                    Text(displayModel.isEmpty ? DeviceIdentity.detectedName : displayModel)
                        .font(.caption2.weight(.semibold)).padding(7).background(.white.opacity(0.07), in: Capsule())
                }
                PasscodeScene(background: previewBackground, keys: previewKeys, selected: selected,
                    guides: guides, bold: bold, russian: language == "ru", onKey: { digit in
                        selected = digit; choosePhoto(digit: digit)
                    }).frame(maxWidth: 270).frame(maxWidth: .infinity)
                    .disabled(busy || rendering)
                if rendering || loadingPhoto { ProgressView(loadingPhoto ? "Загружаю фото…" : "Обновляю превью…") }
                Toggle("Показывать цифры поверх фото", isOn: $guides).font(.subheadline)
                Text("Коснись кружка, чтобы выбрать фото именно для этой цифры. Сетка в превью служит ориентиром; расположение системных клавиш может отличаться.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var backgroundCard: some View {
        PanelSection(title: "Целое фото фона") {
            Button { choosePhoto(digit: nil) } label: {
                ReferenceRow(title: background == nil ? "Выбрать фон" : "Заменить фон", subtitle: "Фото не нарезается и не заполняет кружки", icon: "photo.fill", color: .cyan)
            }
            if let background {
                Divider()
                Button("Кадрировать фон", systemImage: "crop.rotate") { crop = CropRequest(digit: nil, artwork: background) }
                Button("Применить фото как обои", systemImage: "photo.badge.checkmark") { Task { await applyBackground() } }
                Text("Откроется PosterBoard: выбери добавленные обои «Tendies — фон код-пароля». Клавиши применяются отдельной кнопкой ниже.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Убрать фон из черновика", role: .destructive) { self.background = nil; changed() }
            }
        }.disabled(busy || rendering)
    }
    private var keyCard: some View {
        PanelSection(title: "Клавиша \(selected)") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(PasscodeKeypadLayout.keyOrder, id: \.self) { digit in
                        Button { selected = digit } label: {
                            Text(digit).font(.headline).frame(width: 36, height: 40)
                                .foregroundStyle(selected == digit ? Color.black : Color.white)
                                .background(selected == digit ? Color.cyan : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                                .overlay(alignment: .bottom) { if keys[digit] != nil { Circle().fill(selected == digit ? .black : .cyan).frame(width: 4, height: 4).padding(.bottom, 3) } }
                        }.buttonStyle(.plain)
                    }
                }
            }
            Button { choosePhoto(digit: selected) } label: {
                ReferenceRow(title: "Фото для \(selected)", subtitle: "Другие кружки останутся без изменений", icon: "plus.circle.fill", color: .blue)
            }
            if let source = keys[selected] {
                Divider()
                Button("Редактировать фото клавиши", systemImage: "slider.horizontal.3") {
                    crop = CropRequest(digit: selected, artwork: source)
                }
                Button("Убрать фото из черновика", role: .destructive) { keys.removeValue(forKey: selected); changed() }
                Text("Убрать из черновика не восстанавливает уже применённую клавишу. Для отката используй «Восстановить оригиналы».")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.disabled(busy || rendering)
    }
    private var settingsCard: some View {
        PanelSection(title: "Настройки превью и экспорта") {
            Picker("Язык превью", selection: $language) { Text("Русский").tag("ru"); Text("English").tag("en") }
            Toggle("Жирные цифры в превью", isOn: $bold)
            Text("Системные цифры и подписи рисует iOS. Эти два параметра относятся к предпросмотру.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Своё разрешение экспорта", isOn: $customResolution)
            if customResolution {
                Stepper("Ширина: \(exportWidth) px", value: $exportWidth, in: 640...2048, step: 10)
                Stepper("Высота: \(exportHeight) px", value: $exportHeight, in: 960...4096, step: 10)
            }
        }.disabled(busy)
    }
    private var actionsCard: some View {
        PanelSection(title: "Действия") {
            Button { Task { await applyKeys() } } label: {
                ReferenceRow(title: "Применить клавиши", subtitle: "Только выбранные цифры: \(keys.count) из 10", icon: "paintpalette.fill", color: .blue)
            }.disabled(keys.isEmpty || busy || rendering)
            Divider()
            Button { Task { await exportTheme() } } label: {
                ReferenceRow(title: "Экспорт темы .zip", subtitle: "Целый фон, PNG отдельных клавиш и настройки", icon: "shippingbox.fill", color: .purple)
            }.disabled((keys.isEmpty && background == nil) || busy || rendering)
            Divider()
            Button { confirmRestore = true } label: {
                ReferenceRow(title: "Восстановить оригиналы", subtitle: "Вернуть сохранённые системные файлы", icon: "arrow.uturn.backward", color: .orange)
            }.disabled(busy)
            if working { ProgressView("Подготавливаю…") }
            if engine.isBusy { ProgressView(value: engine.progress); Text(engine.statusLine).font(.caption).foregroundStyle(.secondary) }
            if let summary = engine.summary { Text(summary).font(.footnote).foregroundStyle(engine.errorMessage == nil ? .green : .orange) }
            if let error = engine.errorMessage { Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }
            if !engine.logLines.isEmpty {
                DisclosureGroup("Подробности применения") {
                    Text(engine.logLines.joined(separator: "\n")).font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
    }

    private func choosePhoto(digit: String?) {
        guard !busy else { return }
        pickerOpen = true; photoRequest = PhotoRequest(digit: digit)
    }
    private func changed() {
        revision += 1
        let keys = keys; let background = background
        Self.draftQueue.async {
            do { try PasscodeDraftStore.save(keys: keys, background: background) }
            catch { DispatchQueue.main.async { message = "Черновик не сохранился: \(error.localizedDescription)" } }
        }
    }
    @MainActor private func updatePreview() async {
        rendering = true
        let sources = keys; let backdrop = background
        let result = await Task.detached(priority: .userInitiated) { () -> ([String: UIImage], UIImage?) in
            let size = CGSize(width: 540, height: 1170)
            return (IndependentKeyRenderer.render(sources, screen: size).compactMapValues { UIImage(data: $0) },
                    IndependentKeyRenderer.background(backdrop, screen: size))
        }.value
        guard !Task.isCancelled else { return }
        previewKeys = result.0; previewBackground = result.1; rendering = false
    }
    @MainActor private func applyKeys() async {
        guard !busy, !keys.isEmpty else { return }
        working = true
        let sources = keys; let size = PasscodePhotoRenderer.wallpaperSize()
        let data = await Task.detached(priority: .userInitiated) { IndependentKeyRenderer.render(sources, screen: size) }.value
        working = false
        guard data.count == sources.count else { message = "Не удалось подготовить все выбранные клавиши. Изменения не применены."; return }
        engine.applyKeyImages(data, screenSize: size)
    }
    @MainActor private func applyBackground() async {
        guard !busy, let source = background else { return }
        working = true
        defer { working = false }
        let size = PasscodePhotoRenderer.wallpaperSize()
        let result = await Task.detached(priority: .userInitiated) { () -> PasscodeWallpaperInstallResult in
            guard let png = IndependentKeyRenderer.background(source, screen: size)?.pngData() else {
                var result = PasscodeWallpaperInstallResult(); result.errorMessage = "Не удалось отрисовать фон."; return result
            }
            return PasscodeWallpaperInstaller.install(lockPNG: png, pixelSize: size,
                name: "Tendies — фон код-пароля", onStep: { _ in })
        }.value
        message = result.installed
            ? (result.posterOpened ? "Фон добавлен. Выбери его в PosterBoard." : "Фон добавлен. Открой Настройки → Обои и выбери «Tendies — фон код-пароля».")
            : (result.errorMessage ?? "Не удалось добавить фон.")
    }
    @MainActor private func exportTheme() async {
        guard !busy else { return }
        working = true
        defer { working = false }
        let sources = keys; let backdrop = background
        let size = customResolution ? CGSize(width: CGFloat(exportWidth), height: CGFloat(exportHeight)) : PasscodePhotoRenderer.wallpaperSize()
        let url: URL? = await Task.detached(priority: .userInitiated) {
            let pngs = IndependentKeyRenderer.render(sources, screen: size)
            guard pngs.count == sources.count else { return nil }
            let zip = SimpleZip()
            for (key, data) in pngs { zip.add(name: "keys/\(key).png", data: data) }
            if backdrop != nil {
                guard let png = IndependentKeyRenderer.background(backdrop, screen: size)?.pngData() else { return nil }
                zip.add(name: "wallpaper.png", data: png)
            }
            do {
                zip.add(name: "key-settings.json", data: try JSONEncoder().encode(sources.mapValues { $0.settings }))
                if let backdrop { zip.add(name: "background-settings.json", data: try JSONEncoder().encode(backdrop.settings)) }
                zip.add(name: "README.txt", data: Data("Tendies theme v2. Each keys/<digit>.png belongs only to that digit. wallpaper.png is a full background. This ZIP is an artwork export; it is not .passthm and cannot be imported as .tendies.".utf8))
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("Tendies-\(UUID().uuidString).zip")
                try zip.finalize().write(to: file, options: .atomic); return file
            } catch { return nil }
        }.value
        if let url { share = ShareRequest(url: url) } else { message = "Экспорт не удался. Попробуй меньшее разрешение." }
    }
}
