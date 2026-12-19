import SwiftUI
import UIKit

/// Логика экрана Custom Display: редактирование разрешения экрана устройства
/// через hotd0g (plist com.apple.iokit.IOMobileGraphicsFamily) и его сброс.
@MainActor
final class CustomDisplayModel: ObservableObject {
    @Published var widthText: String
    @Published var heightText: String
    @Published var lockedRatio: Double?
    @Published var connected: Bool
    @Published var savedSize: ResolutionSize?
    @Published var isBusy = false
    @Published var isApplying = false
    @Published var progress = 0.0
    @Published var statusLine = ""
    @Published var logLines: [String] = []
    @Published var errorMessage: String?
    @Published var summary: String?
    @Published var showRespring = false

    private let maxLogLines = 120

    static var nativeSize: ResolutionSize {
        let bounds = UIScreen.main.nativeBounds
        return ResolutionSize(width: Int(bounds.width), height: Int(bounds.height))
    }

    init() {
        let native = Self.nativeSize
        widthText = String(native.width)
        heightText = String(native.height)
        connected = ResolutionManager.isReady
    }

    var native: ResolutionSize { Self.nativeSize }

    var targetSize: ResolutionSize? {
        guard let height = Int(heightText), let width = Int(widthText) else { return nil }
        let size = ResolutionSize(width: width, height: height)
        return size.isValid ? size : nil
    }

    var hasUnsavedChanges: Bool {
        guard let target = targetSize else { return true }
        return target != (savedSize ?? native)
    }

    var aspectText: String {
        guard let size = targetSize else { return "—" }
        let divisor = Self.gcd(size.width, size.height)
        return "\(size.width / divisor) : \(size.height / divisor)"
    }

    var currentLabel: String {
        guard connected else { return "hotd0g не запущен" }
        if let savedSize { return "\(savedSize.label) px" }
        return "Нативное (\(native.label))"
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 { (x, y) = (y, x % y) }
        return max(x, 1)
    }

    // MARK: - Загрузка текущего состояния

    func refresh() {
        guard !isBusy else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if !Hotd0gEngine.isReady {
                try? Hotd0gEngine.prepare()
            }
            let ready = Hotd0gEngine.isReady
            var saved: ResolutionSize?
            if ready {
                saved = try? ResolutionManager.shared.currentOverride()
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isBusy = false
                    self.connected = ready
                    self.savedSize = saved
                    let native = self.native
                    self.widthText = String(saved?.width ?? native.width)
                    self.heightText = String(saved?.height ?? native.height)
                }
            }
        }
    }

    // MARK: - Редактирование полей

    func updateWidth(_ text: String) {
        let digits = String(text.filter { $0.isASCII && $0.isNumber }.prefix(4))
        widthText = digits
        guard let ratio = lockedRatio, ratio > 0, let value = Double(digits), value > 0 else { return }
        heightText = String(Int((value / ratio).rounded()))
    }

    func updateHeight(_ text: String) {
        let digits = String(text.filter { $0.isASCII && $0.isNumber }.prefix(4))
        heightText = digits
        guard let ratio = lockedRatio, ratio > 0, let value = Double(digits), value > 0 else { return }
        widthText = String(Int((value * ratio).rounded()))
    }

    func setLockedRatio(_ locked: Bool) {
        if locked, let target = targetSize {
            lockedRatio = Double(target.width) / Double(target.height)
        } else {
            lockedRatio = nil
        }
    }

    func selectPreset(width: Int, height: Int) {
        widthText = String(width)
        heightText = String(height)
        if lockedRatio != nil {
            lockedRatio = Double(width) / Double(height)
        }
    }

    func selectNative() {
        selectPreset(width: native.width, height: native.height)
    }

    // MARK: - Применение и сброс

    func apply() {
        guard !isBusy else { return }
        guard let target = targetSize, target.isValid else {
            errorMessage = ResolutionManagerError.invalidBounds.localizedDescription
            return
        }
        let native = self.native
        isBusy = true
        isApplying = true
        progress = 0.03
        statusLine = "Подготовка hotd0g…"
        errorMessage = nil
        summary = nil
        logLines.removeAll()
        appendLog("Запрошено разрешение \(target.label) px (нативное \(native.label) px).")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let log: (String) -> Void = { line in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.appendLog(line) }
                }
            }
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                log("hotd0g: доступ к Preferences…")
                try ResolutionManager.shared.setResolution(
                    width: target.width,
                    height: target.height,
                    nativeWidth: native.width,
                    nativeHeight: native.height,
                    onLog: log
                )
                log("Применяю изменения в системе…")
                ResolutionManager.applyDisplayStack(onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.finishApply(target) }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.fail(error) }
                }
            }
        }
    }

    func reset() {
        guard !isBusy else { return }
        isBusy = true
        isApplying = true
        progress = 0.03
        statusLine = "Подготовка hotd0g…"
        errorMessage = nil
        summary = nil
        logLines.removeAll()
        appendLog("Возврат к нативному разрешению \(native.label) px.")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let log: (String) -> Void = { line in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.appendLog(line) }
                }
            }
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                try ResolutionManager.shared.resetResolution(onLog: log)
                log("Применяю изменения в системе…")
                ResolutionManager.applyDisplayStack(onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.finishReset() }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.fail(error) }
                }
            }
        }
    }

    private func finishApply(_ size: ResolutionSize) {
        isBusy = false
        isApplying = false
        progress = 1.0
        savedSize = size
        connected = ResolutionManager.isReady
        statusLine = "Готово"
        summary = "Разрешение \(size.label) px записано. Интерфейс перезапускается…"
        appendLog("Готово. Если картинка не изменилась — перезагрузи устройство.")
        scheduleRespring()
    }

    private func finishReset() {
        isBusy = false
        isApplying = false
        progress = 1.0
        savedSize = nil
        connected = ResolutionManager.isReady
        let native = self.native
        widthText = String(native.width)
        heightText = String(native.height)
        if lockedRatio != nil {
            lockedRatio = Double(native.width) / Double(native.height)
        }
        statusLine = "Готово"
        summary = "Нативное разрешение восстановлено. Интерфейс перезапускается…"
        appendLog("Готово. Если картинка не изменилась — перезагрузи устройство.")
        scheduleRespring()
    }

    private func fail(_ error: Error) {
        isBusy = false
        isApplying = false
        progress = 0
        statusLine = "Ошибка"
        connected = ResolutionManager.isReady
        errorMessage = error.localizedDescription
        appendLog("Ошибка: \(error.localizedDescription)")
    }

    private func scheduleRespring() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            MainActor.assumeIsolated { self?.showRespring = true }
        }
    }

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > maxLogLines {
            logLines.removeFirst(logLines.count - maxLogLines)
        }
        if isBusy { statusLine = line }
    }
}

struct CustomDisplayView: View {
    @StateObject private var model = CustomDisplayModel()
    @AppStorage("device.display.model") private var displayModel = ""
    @State private var confirmRestore = false

    private var deviceName: String {
        displayModel.isEmpty ? DeviceIdentity.detectedName : displayModel
    }

    var body: some View {
        ZStack {
            MenuBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    deviceCard
                    presetsCard
                    editorCard
                    actionsCard
                    warningText
                }
                .padding(16)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })

            if model.showRespring {
                RespringView()
                    .brightness(-1.0)
                    .ignoresSafeArea()
            }
        }
        .onAppear { model.refresh() }
        .alert("Custom Display", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("ОК") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog("Вернуть нативное разрешение?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Восстановить оригинал", role: .destructive) { model.reset() }
        } message: {
            Text("Пользовательский plist будет удалён, интерфейс перезапустится.")
        }
    }

    // MARK: - Карточка устройства

    private var deviceCard: some View {
        PanelSection(title: "ДИСПЛЕЙ") {
            HStack(spacing: 12) {
                Image(systemName: "display")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 36)
                    .background(Color.indigo.gradient, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(deviceName).font(.headline).foregroundStyle(.white)
                    Text("Нативное: \(model.native.label) px").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Text("iOS \(UIDevice.current.systemVersion)").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Divider()
            infoRow("Активное разрешение", value: model.currentLabel, highlight: model.savedSize != nil)
            infoRow("Соотношение сторон", value: model.aspectText, highlight: false)
            infoRow("Пресет", value: model.presetLabel, highlight: false)
        }
    }

    // MARK: - Пресеты

    private var presetsCard: some View {
        PanelSection(title: "ПРЕСЕТЫ") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    presetChip(title: "Нативный", subtitle: "\(model.native.width) × \(model.native.height)", selected: model.targetSize == model.native) {
                        model.selectNative()
                    }
                    ForEach(DisplayPreset.catalog) { preset in
                        presetChip(title: preset.name, subtitle: preset.label, selected: model.targetSize == ResolutionSize(width: preset.width, height: preset.height)) {
                            model.selectPreset(width: preset.width, height: preset.height)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            Text("Нажми на пресет — размеры подставятся в поля ниже. Можно ввести и свои значения.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .disabled(model.isBusy)
    }

    private func presetChip(title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(selected ? .white.opacity(0.85) : .secondary)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? AnyShapeStyle(Color.indigo.opacity(0.65)) : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Color.indigo.opacity(0.9) : Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Ручной редактор

    private var editorCard: some View {
        PanelSection(title: "СВОЁ РАЗРЕШЕНИЕ") {
            dimensionRow("Ширина", unit: "px", text: Binding(
                get: { model.widthText },
                set: { model.updateWidth($0) }
            ))
            Divider()
            dimensionRow("Высота", unit: "px", text: Binding(
                get: { model.heightText },
                set: { model.updateHeight($0) }
            ))
            Divider()
            Toggle("Зафиксировать соотношение сторон", isOn: Binding(
                get: { model.lockedRatio != nil },
                set: { model.setLockedRatio($0) }
            ))
            .font(.subheadline.weight(.medium))
            .disabled(model.targetSize == nil && model.lockedRatio == nil)
            if model.targetSize == nil {
                Text("Ширина 320–4096 px · Высота 480–4096 px")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Text("DPI и плотность система рассчитывает сама из нового размера холста.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(model.isBusy)
    }

    private func dimensionRow(_ title: String, unit: String, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: title == "Ширина" ? "arrow.left.and.right" : "arrow.up.and.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.cyan)
                .frame(width: 26)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
            Spacer(minLength: 8)
            TextField(title, text: text)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(minWidth: 72, maxWidth: 130)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityLabel(title)
            Text(unit).font(.caption).foregroundStyle(.secondary).frame(width: 20, alignment: .leading)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Действия

    private var actionsCard: some View {
        PanelSection(title: "ДЕЙСТВИЯ") {
            actionRow("Применить разрешение", icon: "paintpalette.fill", color: .blue) { model.apply() }
                .disabled(model.isBusy || model.targetSize == nil)
            Divider()
            actionRow("Восстановить оригинал системы", icon: "arrow.uturn.backward", color: .orange, titleColor: .orange) {
                confirmRestore = true
            }
            .disabled(model.isBusy)

            if model.isBusy || model.isApplying {
                Divider()
                ProgressView(value: model.progress).tint(.cyan)
                Text(model.statusLine.isEmpty ? "Выполняю…" : model.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let summary = model.summary {
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(model.errorMessage == nil ? Color.green : Color.orange)
            }
            if let error = model.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }
            if !model.logLines.isEmpty {
                Divider()
                DisclosureGroup("Подробности") {
                    Text(model.logLines.joined(separator: "\n"))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.caption.weight(.semibold))
                .tint(.secondary)
            }
        }
    }

    private var warningText: some View {
        Text("Внимание: смена разрешения меняет системный холст дисплея. После применения возможен чёрный экран или смещение изображения — тогда перезагрузи устройство (боковые кнопки → выключение). Нативный plist сохраняется в Preferences, кнопка восстановления возвращает оригинал.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }

    // MARK: - Вспомогательные элементы

    private func infoRow(_ title: String, value: String, highlight: Bool) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(highlight ? Color.cyan : Color.white)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func actionRow(_ title: String, icon: String, color: Color, titleColor: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 32)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 8))
                Text(title)
                    .foregroundStyle(titleColor)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private extension CustomDisplayModel {
    var presetLabel: String {
        guard let target = targetSize else { return "Другое" }
        if target == native { return "Нативный" }
        if let match = DisplayPreset.catalog.first(where: { $0.width == target.width && $0.height == target.height }) {
            return match.name
        }
        return "Другое"
    }
}
