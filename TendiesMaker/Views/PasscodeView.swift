import SwiftUI
import UIKit

/// Вкладка «Пасскод»: редактор фото (фильтры, цветокоррекция, кадр и геометрия),
/// живой предпросмотр экрана ввода кода и применение темы к настоящему iPhone:
/// PNG-клавиши в кэш TelephonyUI + обои в PosterBoard через hotd0g.
struct PasscodeView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var engine = PasscodeThemeEngine()

    @AppStorage("device.display.model") private var displayModel = ""
    @State private var imageMode = false
    @State private var customResolution = false
    @State private var exportWidth = 1170
    @State private var exportHeight = 2532
    @State private var showDigits = false
    @State private var boldDigits = false
    @State private var language = "ru"
    @State private var showEditor = false
    @State private var share: ThemeShare?
    @State private var exporting = false
    @State private var previewKeys: [String: UIImage] = [:]
    @State private var undoStack: [PasscodePhotoSettings] = []
    @State private var redoStack: [PasscodePhotoSettings] = []
    private struct ThemeShare: Identifiable { let id = UUID(); let url: URL }
    @State private var photo: UIImage?
    @State private var photoToken = 0
    @State private var picker = false
    @State private var loadingPhoto = false
    @State private var adjustments = PasscodePhotoSettings()
    @State private var previewDigits = 4
    @State private var previewCanvas: UIImage?
    @State private var previewWallpaper: UIImage?
    @State private var previewKeyCell: UIImage?
    @State private var renderingPreview = false
    @State private var alertMessage: String?

    private struct PreviewInput: Hashable {
        let token: Int
        let settings: PasscodePhotoSettings
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 18) {
                        previewSection
                        DisclosureGroup("Редактировать", isExpanded: $showEditor) {
                            VStack(spacing: 18) {
                                filtersSection
                                colorSection
                                geometrySection
                                HStack {
                                    Button("Отменить", systemImage: "arrow.uturn.backward") { undoEdit() }.disabled(undoStack.isEmpty)
                                    Spacer()
                                    Button("Повторить", systemImage: "arrow.uturn.forward") { redoEdit() }.disabled(redoStack.isEmpty)
                                }
                            }.padding(.top, 16)
                        }.padding(16).background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 28))
                        applySection
                        creditsFooter
                    }
                    .padding(20)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Кастомизация пароля")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $picker) {
                PhotoPicker(onLoading: {
                    loadingPhoto = true
                }, onFailure: { message in
                    loadingPhoto = false
                    alertMessage = message
                }) { image in
                    loadingPhoto = false
                    photo = image
                    photoToken += 1
                    undoStack.removeAll(); redoStack.removeAll()
                    adjustments = .neutral
                    previewWallpaper = nil
                    previewKeyCell = nil
                }
            }
            .alert("Пасскод", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("ОК") { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .onChange(of: showEditor) { _, open in if open { rememberEdit() } }
            .sheet(item: $share) { ActivityView(items: [$0.url]) }
            .onAppear {
                engine.refreshBackupStats()
            }
            .task(id: PreviewInput(token: photoToken, settings: adjustments)) {
                await refreshPreview()
            }
        }
    }

    // MARK: - Секции

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            LiquidGlassCard {
                Button { imageMode.toggle() } label: {
                    ReferenceRow(title: imageMode ? "Перейти в режим кружков" : "Перейти в режим изображения",
                                 subtitle: "Одна фотография для оформления клавиш", icon: imageMode ? "circle.grid.3x3.fill" : "rectangle.portrait.fill", color: .cyan)
                }
            }
            HStack {
                Text("Интерактивное превью").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text(displayModel.isEmpty ? DeviceIdentity.detectedName : displayModel)
                    .font(.caption2.weight(.bold)).padding(7).background(Color(white: 0.13), in: Capsule())
            }
            LiquidGlassCard {
                VStack(spacing: 18) {
                    Toggle("Кастомное разрешение (экспорт)", isOn: $customResolution)
                        .font(.subheadline.weight(.semibold))
                    if customResolution {
                        Stepper("Ширина: \(exportWidth) px", value: $exportWidth, in: 640...2048, step: 10)
                        Stepper("Высота: \(exportHeight) px", value: $exportHeight, in: 960...4096, step: 10)
                    }
                    Divider()
                    Toggle("Растянуть", isOn: Binding(get: { adjustments.fit == .stretch }, set: {
                        rememberEdit(); adjustments.fit = $0 ? .stretch : .fill
                    }))
                    Button {
                        rememberEdit(); adjustments.sliceKeys = true; imageMode = false
                    } label: {
                        Label("Нарезать на кружочки", systemImage: "circle.grid.3x3.fill")
                            .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 7)
                    }.buttonStyle(.borderedProminent).tint(.cyan).disabled(photo == nil)
                    Divider()
                    if imageMode {
                        ThemeImageCanvas(image: previewCanvas, settings: $adjustments, beginEditing: rememberEdit)
                            .frame(maxWidth: 210).frame(maxWidth: .infinity)
                    } else {
                        keypadEditor.frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    if loadingPhoto || renderingPreview { ProgressView("Подготовка изображения…") }
                    Button { picker = true } label: {
                        Label(photo == nil ? "Выбрать изображение" : "Заменить изображение", systemImage: "photo.badge.plus")
                    }.buttonStyle(.bordered).disabled(loadingPhoto)
                    Text("Нажми на кружок, чтобы выбрать фото. После нарезки каждый кружок показывает свою часть изображения.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var keypadEditor: some View {
        VStack(spacing: 12) {
            ForEach(Array(PasscodeKeypadLayout.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 12) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                        if key.isEmpty { Color.clear.frame(width: 56, height: 56) }
                        else {
                            Button { picker = true } label: {
                                ZStack {
                                    Circle().fill(Color(white: 0.23))
                                    if let image = previewKeys[key] {
                                        keyArtwork(image)
                                    }
                                    if showDigits {
                                        Text(key).font(.system(size: 26, weight: boldDigits ? .bold : .regular)).foregroundStyle(.white)
                                    } else if photo == nil {
                                        Image(systemName: "plus").font(.title2.bold()).foregroundStyle(.gray)
                                    }
                                }.frame(width: 56, height: 56).clipShape(Circle())
                            }.accessibilityLabel("Изображение клавиши \(key)")
                        }
                    }
                }
            }
        }.padding(10).background(Color.black, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.13)))
    }

    private func keyArtwork(_ image: UIImage) -> some View {
        let diameter = max(1, min(image.size.width * 0.75, image.size.height))
        return Image(uiImage: image).resizable()
            .frame(width: image.size.width * 56 / diameter, height: image.size.height * 56 / diameter)
    }

    private var filtersSection: some View {
        PanelSection(title: "Фильтры") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(PasscodePhotoFilter.allCases) { filter in
                        let selected = adjustments.filter == filter
                        Button {
                            adjustments.filter = filter
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: filter.systemIcon)
                                    .font(.system(size: 18, weight: .semibold))
                                Text(filter.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .frame(width: 82, height: 62)
                            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.72))
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(selected ? settings.accent.opacity(0.32) : Color.white.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(selected ? settings.accent : Color.white.opacity(0.1),
                                            lineWidth: selected ? 1.6 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .disabled(photo == nil)
            .opacity(photo == nil ? 0.5 : 1)

            Text("Фильтр и цветокоррекция применяются и к фото на обоях, и к кружкам клавиш.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var colorSection: some View {
        PanelSection(title: "Цветокоррекция") {
            VStack(spacing: 14) {
                AdjustmentSliderRow(title: "Яркость", value: $adjustments.brightness,
                                    range: PasscodePhotoSettings.brightnessRange, tint: settings.accent) {
                    passcodeSignedPercent($0 / 0.5)
                }
                AdjustmentSliderRow(title: "Контраст", value: $adjustments.contrast,
                                    range: PasscodePhotoSettings.contrastRange, tint: settings.accent) {
                    passcodeSignedPercent($0 / 0.5)
                }
                AdjustmentSliderRow(title: "Насыщенность", value: $adjustments.saturation,
                                    range: PasscodePhotoSettings.saturationRange, tint: settings.accent) {
                    passcodeSignedPercent($0)
                }
                AdjustmentSliderRow(title: "Температура", value: $adjustments.temperature,
                                    range: PasscodePhotoSettings.temperatureRange, tint: settings.accent) {
                    passcodeTemperatureText($0)
                }
                AdjustmentSliderRow(title: "Оттенок", value: $adjustments.tint,
                                    range: PasscodePhotoSettings.tintRange, tint: settings.accent) {
                    passcodeTintText($0)
                }
            }
            .disabled(photo == nil)
            .opacity(photo == nil ? 0.5 : 1)

            HStack(alignment: .top, spacing: 10) {
                Text("Температура: минус — холоднее, плюс — теплее. Оттенок: минус — зеленее, плюс — пурпурнее. Двойное касание по крутилке кадра сбрасывает её значение.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("Сбросить цвет") {
                    resetColor()
                }
                .font(.footnote.weight(.semibold))
                .disabled(photo == nil || !adjustments.hasColorEdits)
            }
        }
    }

    private var geometrySection: some View {
        PanelSection(title: "Кадр и геометрия") {
            Picker("Кадр", selection: $adjustments.fit) {
                ForEach(PasscodePhotoFit.allCases) { fit in
                    Text(fit.title).tag(fit)
                }
            }
            .pickerStyle(.segmented)

            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ], spacing: 8) {
                GeometryButton(title: "Поворот ↺ 90°", icon: "arrow.counterclockwise",
                               tint: settings.accent, active: false) {
                    adjustments.rotateQuarter(-1)
                }
                GeometryButton(title: "Поворот ↻ 90°", icon: "arrow.clockwise",
                               tint: settings.accent, active: false) {
                    adjustments.rotateQuarter(1)
                }
                GeometryButton(title: adjustments.flipHorizontal ? "Отражено ↔" : "Отразить ↔",
                               icon: "arrow.left.and.right", tint: settings.accent,
                               active: adjustments.flipHorizontal) {
                    adjustments.flipHorizontalAxis()
                }
                GeometryButton(title: adjustments.flipVertical ? "Отражено ↕" : "Отразить ↕",
                               icon: "arrow.up.and.down", tint: settings.accent,
                               active: adjustments.flipVertical) {
                    adjustments.flipVerticalAxis()
                }
            }

            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 14) {
                PasscodeDial(title: "Размер", value: $adjustments.zoom,
                             range: PasscodePhotoSettings.zoomRange, defaultValue: 1.0,
                             tint: settings.accent) {
                    String(format: "×%.2f", $0)
                }
                PasscodeDial(title: "Доворот", value: $adjustments.angle,
                             range: PasscodePhotoSettings.angleRange, defaultValue: 0,
                             tint: settings.accent) {
                    passcodeAngleText($0)
                }
                PasscodeDial(title: "Сдвиг ↔", value: $adjustments.offsetX,
                             range: PasscodePhotoSettings.offsetRange, defaultValue: 0,
                             tint: settings.accent) {
                    String(format: "%+.0f%%", $0 * 100)
                }
                PasscodeDial(title: "Сдвиг ↕", value: $adjustments.offsetY,
                             range: PasscodePhotoSettings.offsetRange, defaultValue: 0,
                             tint: settings.accent) {
                    String(format: "%+.0f%%", $0 * 100)
                }
            }

            HStack(alignment: .center, spacing: 8) {
                Text(geometrySummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button("Сбросить кадр") {
                    resetFrame()
                }
                .font(.footnote.weight(.semibold))
                .disabled(!isFrameEdited)
            }

            Text("«Заполнить» увеличивает фото до краёв экрана, «Вписать» показывает целиком. Сдвиги считаются в долях кадра (до ±50%).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .disabled(photo == nil)
        .opacity(photo == nil ? 0.5 : 1)
    }

    private var applySection: some View {
        PanelSection(title: "Действия") {
            Picker("Язык превью", selection: $language) {
                Text("Русский (RU)").tag("ru")
                Text("English (EN)").tag("en")
            }
            Text(language == "ru" ? "Введите код-пароль" : "Enter Passcode").font(.subheadline).foregroundStyle(.secondary)
            Toggle("Показывать цифры в превью", isOn: $showDigits)
            Toggle("Жирный шрифт превью", isOn: $boldDigits)
            Text("Здесь меняется оформление, не сам пароль. Язык и начертание системных надписей задаются в настройках iOS.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Button { Task { await exportTheme() } } label: {
                Label(exporting ? "Собираю архив…" : "Экспорт темы .zip", systemImage: "shippingbox.fill")
                    .foregroundStyle(.purple).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            }.disabled(photo == nil || exporting || renderingPreview)
            Divider()
            Button {
                applyTheme()
            } label: {
                HStack(spacing: 10) {
                    if engine.isBusy {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "wand.and.stars")
                    }
                    Text(engine.isBusy ? "Применяю…" : "Применить код-пароль")
                    Spacer()
                    if !engine.isBusy {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .opacity(0.7)
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
            }
            .buttonStyle(.borderedProminent)
            .tint(settings.accent)
            .disabled(photo == nil || engine.isBusy)

            Button(role: .destructive) {
                engine.restore()
            } label: {
                Label("Восстановить оригиналы", systemImage: "arrow.uturn.backward.circle")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .disabled(engine.isBusy)

            if engine.backupFileCount > 0 || engine.installedPosterCount > 0 {
                Text("Сохранено в приложении: файлов клавиатуры — \(engine.backupFileCount)"
                     + (engine.installedPosterCount > 0 ? ", обоев — \(engine.installedPosterCount)" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if engine.isBusy || engine.progress > 0 {
                VStack(spacing: 6) {
                    ProgressView(value: engine.isBusy ? engine.progress : 1.0)
                        .tint(settings.accent)
                    if !engine.statusLine.isEmpty {
                        Text(engine.statusLine)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .lineLimit(2)
                    }
                }
            }

            if let summary = engine.summary {
                Label(summary, systemImage: engine.errorMessage == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(engine.errorMessage == nil ? Color.green : Color.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let error = engine.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !engine.logLines.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(engine.logLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.72))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(10)
                }
                .frame(maxHeight: 170)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
            }

            Text("Что изменится: PNG-кружки клавиатуры в системном кэше TelephonyUI и новые обои «Tendies Maker» в галерее PosterBoard (Настройки → Обои). Заголовок, точки, SOS и «Отменить» рисует сама iOS — приложение их не меняет. Если кэша TelephonyUI ещё нет, один раз открой системный экран ввода кода и повтори. Резервные копии оригиналов хранятся в приложении.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var creditsFooter: some View {
        VStack(spacing: 4) {
            Text("TendiesMaker · тема экрана код-пароля")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Основано на hotd0g (GPL-3.0) и swiss-knife (AGPL-3.0); подход к CAML — PosterLab (MIT). TendiesMaker распространяется по AGPL-3.0.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }

    // MARK: - Предпросмотр

    @MainActor
    private func refreshPreview() async {
        guard let photo else {
            previewWallpaper = nil
            previewKeyCell = nil
            previewKeys = [:]
            previewCanvas = nil
            renderingPreview = false
            return
        }
        let snapshot = adjustments.normalized()
        renderingPreview = true
        // Небольшая задержка, чтобы перетаскивание ползунков не запускало рендер на каждый пиксель.
        try? await Task.sleep(nanoseconds: 70_000_000)
        guard !Task.isCancelled else { return }

        let target = CGSize(width: 780, height: 1690)
        let result: (UIImage?, [String: Data], UIImage?) = await Task.detached(priority: .userInitiated) {
            guard let base = PasscodePhotoRenderer.adjusted(photo, settings: snapshot,
                                                            maxDimension: max(target.width, target.height) * 1.6) else {
                return (nil, [:], nil)
            }
            let wallpaper = PasscodePhotoRenderer.wallpaper(base: base, settings: snapshot, targetSize: target)
            let canvas = PasscodePhotoRenderer.keypadCanvasSize(forScreen: target)
            let keys = PasscodeKeypadRenderer.renderKeyPNGs(base: base, settings: snapshot, canvas: canvas)
            return (wallpaper, keys, PasscodePhotoRenderer.wallpaper(base: base, settings: snapshot, targetSize: canvas))
        }.value
        guard !Task.isCancelled else { return }
        if let wallpaper = result.0 { previewWallpaper = wallpaper }
        previewCanvas = result.2
        previewKeys = result.1.compactMapValues { UIImage(data: $0) }
        previewKeyCell = previewKeys["1"]
        renderingPreview = false
    }

    // MARK: - Действия

    private func rememberEdit() {
        if undoStack.last != adjustments { undoStack.append(adjustments) }
        if undoStack.count > 30 { undoStack.removeFirst() }
        redoStack.removeAll()
    }
    private func undoEdit() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(adjustments); adjustments = previous
    }
    private func redoEdit() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(adjustments); adjustments = next
    }
    @MainActor private func exportTheme() async {
        guard let photo, !exporting else { return }
        exporting = true
        defer { exporting = false }
        let snapshot = adjustments.normalized()
        let target = customResolution ? CGSize(width: exportWidth, height: exportHeight) : PasscodePhotoRenderer.wallpaperSize()
        let result: URL? = await Task.detached(priority: .userInitiated) {
            guard let base = PasscodePhotoRenderer.adjusted(photo, settings: snapshot, maxDimension: max(target.width, target.height) * 1.6),
                  let wallpaper = PasscodePhotoRenderer.wallpaper(base: base, settings: snapshot, targetSize: target)?.pngData() else { return nil }
            let keys = PasscodeKeypadRenderer.renderKeyPNGs(base: base, settings: snapshot,
                canvas: PasscodePhotoRenderer.keypadCanvasSize(forScreen: target))
            guard keys.count == 10 else { return nil }
            let zip = SimpleZip()
            zip.add(name: "wallpaper.png", data: wallpaper)
            for key in PasscodeKeypadLayout.keyOrder {
                if let png = keys[key] { zip.add(name: "keys/\(key).png", data: png) }
            }
            guard let data = try? JSONEncoder().encode(snapshot) else { return nil }
            zip.add(name: "settings.json", data: data)
            zip.add(name: "README.txt", data: Data("TendiesMaker theme v1. PNG artwork and photo settings. Not a .passthm package. Does not change the device passcode. System labels are rendered by iOS.".utf8))
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Tendies-\(UUID().uuidString).zip")
            do { try zip.finalize().write(to: url, options: .atomic); return url } catch { return nil }
        }.value
        if let result { share = ThemeShare(url: result) }
        else { alertMessage = "Не удалось экспортировать тему. Попробуй меньшее разрешение." }
    }

    private func applyTheme() {
        guard let photo, !engine.isBusy else { return }
        let target = PasscodePhotoRenderer.wallpaperSize()
        engine.apply(photo: photo, settings: adjustments.normalized(),
                     wallpaperSize: target, installWallpaper: true)
    }

    private func resetAll() {
        rememberEdit()
        adjustments = .neutral
    }

    private func resetColor() {
        rememberEdit()
        adjustments.filter = .original
        adjustments.brightness = 0
        adjustments.contrast = 0
        adjustments.saturation = 0
        adjustments.temperature = 0
        adjustments.tint = 0
    }

    private func resetFrame() {
        rememberEdit()
        adjustments.fit = .fill
        adjustments.zoom = 1.0
        adjustments.angle = 0
        adjustments.quarterTurns = 0
        adjustments.flipHorizontal = false
        adjustments.flipVertical = false
        adjustments.offsetX = 0
        adjustments.offsetY = 0
    }

    private var isFrameEdited: Bool {
        adjustments.fit != .fill || adjustments.zoom != 1.0 || adjustments.angle != 0 ||
        adjustments.quarterTurns != 0 || adjustments.flipHorizontal || adjustments.flipVertical ||
        adjustments.offsetX != 0 || adjustments.offsetY != 0
    }

    private var geometrySummary: String {
        var parts: [String] = ["Поворот 90°: \(adjustments.quarterTurns * 90)°"]
        if adjustments.angle != 0 {
            parts.append("доворот \(passcodeAngleText(adjustments.angle))")
        }
        if adjustments.flipHorizontal { parts.append("↔") }
        if adjustments.flipVertical { parts.append("↕") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Вспомогательные представления

/// Строка ползунка цветокоррекции с подписью и значением.
private struct AdjustmentSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color
    let valueText: (Double) -> String

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.9))
                Spacer(minLength: 8)
                Text(valueText(value))
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Slider(value: $value, in: range)
                .tint(tint)
        }
    }
}

/// Кнопка геометрии (поворот на 90°, отражение).
private struct GeometryButton: View {
    let title: String
    let icon: String
    let tint: Color
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .padding(.horizontal, 6)
            .foregroundStyle(active ? Color.white : Color.white.opacity(0.85))
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? tint.opacity(0.32) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(active ? tint : Color.white.opacity(0.1), lineWidth: active ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Предпросмотр экрана ввода кода: фото-обои, заголовок, точки, клавиатура с
/// отрисованными PNG-кружками, SOS / «Отменить» и домашний индикатор.
/// Часы и дата не показываются — как в макете.
private struct PasscodePhonePreview: View {
    let photo: UIImage?
    let wallpaper: UIImage?
    let keyCell: UIImage?
    @Binding var adjustments: PasscodePhotoSettings
    var codeLength: Int = 4

    @State private var dragStart: CGSize?
    @State private var zoomStart: Double?
    @State private var angleStart: Double?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let corner = w * 0.145
            ZStack {
                previewBackground(w: w, h: h)
                chrome(w: w, h: h)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.white.opacity(0.16), lineWidth: 1.2)
            )
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.black)
                    .frame(width: w * 0.27, height: max(8, w * 0.072))
                    .padding(.top, h * 0.016)
            }
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 12)
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .gesture(dragGesture(w: w, h: h))
            .simultaneousGesture(magnifyGesture)
            .simultaneousGesture(rotateGesture)
        }
        .aspectRatio(9.0 / 19.5, contentMode: .fit)
    }

    // MARK: Фон

    @ViewBuilder
    private func previewBackground(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            if let wallpaper {
                Image(uiImage: wallpaper)
                    .resizable()
                    .scaledToFill()
                    .frame(width: w, height: h)
                    .clipped()
            } else if photo != nil {
                LinearGradient(colors: [Color(red: 0.13, green: 0.12, blue: 0.22),
                                        Color(red: 0.05, green: 0.05, blue: 0.10)],
                               startPoint: .top, endPoint: .bottom)
                ProgressView().tint(Color.white.opacity(0.8))
            } else {
                LinearGradient(colors: [Color(red: 0.12, green: 0.13, blue: 0.20),
                                        Color(red: 0.03, green: 0.03, blue: 0.06)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: w * 0.035) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: w * 0.13, weight: .light))
                        .foregroundStyle(Color.white.opacity(0.5))
                    Text("Выбери фото — оно станет фоном и рисунком клавиш")
                        .font(.system(size: w * 0.042, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, w * 0.12)
                }
            }
            if photo != nil {
                LinearGradient(colors: [Color.black.opacity(0.38), Color.black.opacity(0.10), Color.black.opacity(0.50)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }

    // MARK: Содержимое экрана

    private func chrome(w: CGFloat, h: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer().frame(height: h * 0.165)

            Text("Введите код-пароль")
                .font(.system(size: w * 0.054, weight: .semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                .padding(.horizontal, w * 0.08)

            HStack(spacing: w * 0.03) {
                ForEach(0..<max(1, codeLength), id: \.self) { _ in
                    Circle()
                        .fill(Color.white)
                        .frame(width: max(6, w * 0.034), height: max(6, w * 0.034))
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
            }
            .padding(.top, h * 0.022)

            Spacer(minLength: h * 0.03)

            keypad(w: w)

            HStack {
                Text("SOS")
                    .font(.system(size: w * 0.045, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                Spacer()
                Text("Отменить")
                    .font(.system(size: w * 0.045, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
            }
            .padding(.horizontal, w * 0.125)
            .padding(.top, h * 0.024)

            Capsule()
                .fill(Color.white.opacity(0.9))
                .frame(width: w * 0.36, height: max(3.5, w * 0.013))
                .padding(.top, h * 0.014)
                .padding(.bottom, h * 0.012)
        }
        .frame(width: w, height: h)
    }

    /// Сетка 3×4 из клеток холста клавиатуры (как в системном кэше TelephonyUI):
    /// клетки примыкают друг к другу, круг занимает 75% ширины клетки.
    private func keypad(w: CGFloat) -> some View {
        let probe = CGSize(width: 1170, height: 2532)
        let canvas = PasscodePhotoRenderer.keypadCanvasSize(forScreen: probe)
        let gridWidth = w * (canvas.width / probe.width)
        let cellWidth = gridWidth / 3
        let cellAspect = (canvas.height / 4) / (canvas.width / 3)
        let cellHeight = cellWidth * cellAspect
        let circle = cellWidth * 0.75

        return VStack(spacing: 0) {
            ForEach(Array(PasscodeKeypadLayout.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, keyID in
                        if keyID.isEmpty {
                            Color.clear.frame(width: cellWidth, height: cellHeight)
                        } else {
                            keyCellView(keyID, cellWidth: cellWidth, cellHeight: cellHeight,
                                        circle: circle, phoneWidth: w)
                        }
                    }
                }
            }
        }
        .frame(width: gridWidth)
    }

    private func keyCellView(_ keyID: String, cellWidth: CGFloat, cellHeight: CGFloat,
                             circle: CGFloat, phoneWidth w: CGFloat) -> some View {
        let subtext = PasscodeKeypadLayout.subtext(for: keyID)
        return ZStack {
            Circle()
                .fill(Color.white.opacity(0.15))
                .frame(width: circle, height: circle)
            if let keyCell {
                Image(uiImage: keyCell)
                    .resizable()
                    .scaledToFit()
                    .frame(width: cellWidth, height: cellHeight)
                    .opacity(0.9)
            }
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                .frame(width: circle, height: circle)
            VStack(spacing: -w * 0.002) {
                Text(keyID)
                    .font(.system(size: w * 0.088, weight: .regular))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                if !subtext.isEmpty {
                    Text(subtext)
                        .font(.system(size: w * 0.025, weight: .semibold))
                        .kerning(w * 0.004)
                        .foregroundStyle(Color.white.opacity(0.88))
                        .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                }
            }
            .offset(y: subtext.isEmpty ? 0 : -w * 0.006)
        }
        .frame(width: cellWidth, height: cellHeight)
    }

    // MARK: Жесты

    private func dragGesture(w: CGFloat, h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard photo != nil else { return }
                if dragStart == nil {
                    dragStart = CGSize(width: adjustments.offsetX, height: adjustments.offsetY)
                }
                let start = dragStart ?? .zero
                let nextX = Double(start.width) + Double(value.translation.width / max(w, 1))
                let nextY = Double(start.height) + Double(value.translation.height / max(h, 1))
                adjustments.offsetX = min(0.5, max(-0.5, nextX))
                adjustments.offsetY = min(0.5, max(-0.5, nextY))
            }
            .onEnded { _ in dragStart = nil }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard photo != nil else { return }
                if zoomStart == nil { zoomStart = adjustments.zoom }
                let base = zoomStart ?? adjustments.zoom
                let next = base * Double(value.magnification)
                adjustments.zoom = min(PasscodePhotoSettings.zoomRange.upperBound,
                                       max(PasscodePhotoSettings.zoomRange.lowerBound, next))
            }
            .onEnded { _ in zoomStart = nil }
    }

    private var rotateGesture: some Gesture {
        RotateGesture()
            .onChanged { value in
                guard photo != nil else { return }
                if angleStart == nil { angleStart = adjustments.angle }
                let base = angleStart ?? adjustments.angle
                let next = base + Double(value.rotation.degrees)
                adjustments.angle = min(PasscodePhotoSettings.angleRange.upperBound,
                                        max(PasscodePhotoSettings.angleRange.lowerBound, next))
            }
            .onEnded { _ in angleStart = nil }
    }
}

// MARK: - Форматирование значений

private func passcodeSignedPercent(_ value: Double) -> String {
    let percent = Int((value * 100).rounded())
    return percent == 0 ? "0%" : String(format: "%+d%%", percent)
}

private func passcodeAngleText(_ value: Double) -> String {
    abs(value) < 0.5 ? "0°" : String(format: "%+.0f°", value)
}

private func passcodeTemperatureText(_ value: Double) -> String {
    let percent = passcodeSignedPercent(value)
    if value < -0.02 { return "\(percent) · холоднее" }
    if value > 0.02 { return "\(percent) · теплее" }
    return "нейтрально"
}

private func passcodeTintText(_ value: Double) -> String {
    let percent = passcodeSignedPercent(value)
    if value < -0.02 { return "\(percent) · зеленее" }
    if value > 0.02 { return "\(percent) · пурпурнее" }
    return "нейтрально"
}
