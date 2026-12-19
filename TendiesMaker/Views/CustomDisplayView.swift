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
    var onClose: (() -> Void)? = nil
    @StateObject private var model = CustomDisplayModel()
    @AppStorage("device.display.model") private var displayModel = ""
    @State private var confirmRestore = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var deviceName: String { displayModel.isEmpty ? DeviceIdentity.detectedName : displayModel }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    displayPreview
                    currentCard
                    presetsCard
                    editorCard
                    restoreCard
                    operationStatus
                    warningText
                }.padding(20).padding(.bottom, 12)
            }.scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { applyBar }
            if model.showRespring {
                RespringView().brightness(-1.0).ignoresSafeArea()
            }
        }
        .tint(.white)
        .navigationTitle("Custom Display").navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                            .frame(width: 34, height: 34).background(.white.opacity(0.08), in: Circle())
                    }.disabled(model.isBusy).accessibilityLabel("Назад")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { hideKeyboard() }
            }
        }
        .interactiveDismissDisabled(model.isBusy)
        .onAppear { model.refresh() }
        .alert("Custom Display", isPresented: Binding(
            get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }
        )) { Button("ОК") { model.errorMessage = nil } } message: { Text(model.errorMessage ?? "") }
        .confirmationDialog("Вернуть нативное разрешение?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Восстановить оригинал", role: .destructive) { model.reset() }
        } message: { Text("Пользовательский plist будет удалён, интерфейс перезапустится.") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Твой экран.\nТвой масштаб.").font(.system(size: 34, weight: .bold)).tracking(-1.1)
            Text("\(deviceName) · iOS \(UIDevice.current.systemVersion)")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        }
    }
    private var displayPreview: some View {
        VStack(spacing: 16) {
            HStack {
                Label("Превью пропорций", systemImage: "viewfinder").font(.system(size: 12, weight: .medium))
                Spacer()
                Text(model.aspectText).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            }
            ForgeDisplayCanvas(size: model.targetSize ?? model.native)
                .frame(height: 205)
                .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: model.targetSize)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.targetSize?.label ?? "— × —").font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit()
                Text("px").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Text("Превью меняется при вводе. Система — после применения.")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding(18).frame(maxWidth: .infinity).forgeSurface(radius: 28)
    }
    private var currentCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: model.savedSize == nil ? "iphone" : "checkmark.circle")
                .font(.system(size: 21, weight: .light)).frame(width: 28)
            VStack(alignment: .leading, spacing: 6) {
                Text("Сейчас в системе").font(.system(size: 12)).foregroundStyle(.secondary)
                Text(model.connected ? model.currentLabel : "Не удалось прочитать")
                    .font(.system(size: 16, weight: .semibold)).monospacedDigit()
                Text("Нативное: \(model.native.label) px").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if model.isBusy && !model.isApplying { ProgressView().tint(.white) }
        }.padding(18).forgeSurface(radius: 22)
    }
    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Быстрый выбор").font(.system(size: 19, weight: .semibold)).tracking(-0.4)
                Spacer()
                Text("\(DisplayPreset.catalog.count + 1)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    presetChip("Нативный", subtitle: model.native.label, selected: model.targetSize == model.native) { model.selectNative() }
                    ForEach(DisplayPreset.catalog) { preset in
                        presetChip(preset.name, subtitle: preset.label,
                            selected: model.targetSize == ResolutionSize(width: preset.width, height: preset.height)) {
                            model.selectPreset(width: preset.width, height: preset.height)
                        }
                    }
                }.padding(.vertical, 2)
            }
            Text("Пресет подставляет размеры. Применение — отдельной кнопкой.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }.disabled(model.isBusy)
    }
    private func presetChip(_ title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "iphone").font(.system(size: 13))
                    Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
                Text(subtitle).font(.system(size: 11, design: .monospaced)).opacity(0.65)
            }.padding(14).foregroundStyle(selected ? .black : .white)
                .background(selected ? Color.white : Color(white: 0.1), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(selected ? 0 : 0.08)))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Свои размеры").font(.system(size: 19, weight: .semibold)).tracking(-0.4)
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    dimensionField("Ширина", icon: "arrow.left.and.right", text: Binding(get: { model.widthText }, set: { model.updateWidth($0) }))
                    Text("×").font(.system(size: 22, weight: .light)).foregroundStyle(.secondary).padding(.top, 20)
                    dimensionField("Высота", icon: "arrow.up.and.down", text: Binding(get: { model.heightText }, set: { model.updateHeight($0) }))
                }
                Divider().overlay(.white.opacity(0.05))
                Toggle(isOn: Binding(get: { model.lockedRatio != nil }, set: { model.setLockedRatio($0) })) {
                    HStack(spacing: 10) {
                        Image(systemName: model.lockedRatio == nil ? "lock.open" : "lock").font(.system(size: 17))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Пропорции").font(.system(size: 14, weight: .medium))
                            Text("Связать ширину и высоту").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }.tint(Color(white: 0.42)).disabled(model.targetSize == nil && model.lockedRatio == nil)
                if model.targetSize == nil {
                    Label("Ширина 320–4096 px · Высота 480–4096 px", systemImage: "exclamationmark.circle")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                } else {
                    Text("DPI и плотность система рассчитывает из размера холста.").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.padding(18).forgeSurface()
        }.disabled(model.isBusy)
    }
    private func dimensionField(_ title: String, icon: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                TextField(title, text: text).keyboardType(.numberPad).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.system(size: 25, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.7)
                    .accessibilityLabel("\(title) в пикселях")
                Text("px").font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(12).background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var restoreCard: some View {
        Button { hideKeyboard(); confirmRestore = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 18))
                VStack(alignment: .leading, spacing: 5) {
                    Text("Восстановить оригинал").font(.system(size: 14, weight: .semibold))
                    Text("Вернуть нативный размер экрана").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }.padding(18).forgeSurface(radius: 22)
        }.buttonStyle(ForgePressStyle()).disabled(model.isBusy)
    }
    @ViewBuilder private var operationStatus: some View {
        if model.isBusy || model.summary != nil || model.errorMessage != nil || !model.logLines.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                if model.isBusy || model.isApplying {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text(model.statusLine.isEmpty ? "Выполняю…" : model.statusLine).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                if let summary = model.summary { Label(summary, systemImage: "checkmark.circle").font(.system(size: 12)) }
                if let error = model.errorMessage { Label(error, systemImage: "exclamationmark.circle").font(.system(size: 12)).textSelection(.enabled) }
                if !model.logLines.isEmpty {
                    DisclosureGroup("Журнал операции") {
                        Text(model.logLines.joined(separator: "\n")).font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    }.font(.system(size: 12, weight: .medium))
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading).forgeSurface()
        }
    }
    private var applyBar: some View {
        VStack(spacing: 9) {
            Button { hideKeyboard(); model.apply() } label: {
                HStack(spacing: 10) {
                    if model.isBusy { ProgressView().tint(.black) }
                    Text(model.isBusy ? "Выполняется…" : "Применить разрешение").font(.system(size: 16, weight: .semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold))
                }.foregroundStyle(.black).padding(18).frame(maxWidth: .infinity)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .opacity(model.isBusy || model.targetSize == nil ? 0.5 : 1)
            }.buttonStyle(.plain).disabled(model.isBusy || model.targetSize == nil)
            Text("Применение перезапустит системный интерфейс").font(.system(size: 10)).foregroundStyle(.secondary)
        }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 10).background(.black.opacity(0.96))
    }
    private var warningText: some View {
        Text("Внимание: смена разрешения меняет системный холст дисплея. После применения возможен чёрный экран или смещение изображения — тогда перезагрузи устройство (боковые кнопки → выключение). Нативный plist сохраняется в Preferences, кнопка восстановления возвращает оригинал.")
            .font(.system(size: 11)).foregroundStyle(.secondary)
    }
    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct ForgeDisplayCanvas: View {
    let size: ResolutionSize
    var body: some View {
        GeometryReader { geo in
            let ratio = CGFloat(size.width) / CGFloat(max(size.height, 1))
            let height = min(geo.size.height - 10, (geo.size.width - 80) / max(ratio, 0.01))
            let width = height * ratio
            ZStack {
                RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.04))
                HStack(spacing: 9) {
                    Image(systemName: "arrow.up.and.down").font(.system(size: 10))
                    Text("\(size.height)").font(.system(size: 10, design: .monospaced)).rotationEffect(.degrees(-90)).fixedSize().frame(width: 12)
                    ZStack(alignment: .top) {
                        Image("ForgeBlue").resizable().scaledToFill().frame(width: width, height: height).clipped()
                        VStack {
                            Capsule().fill(.black).frame(width: min(width * 0.35, 54), height: 9).padding(.top, 9)
                            Spacer()
                            HStack(spacing: 4) {
                                ForEach(0..<4) { _ in RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.25)).frame(height: min(width * 0.14, 24)) }
                            }.padding(8).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)).padding(7)
                        }
                    }.frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: min(width * 0.15, 23)))
                        .overlay(RoundedRectangle(cornerRadius: min(width * 0.15, 23)).strokeBorder(.white.opacity(0.3), lineWidth: 2))
                }.foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.accessibilityLabel("Превью пропорций \(size.label) пикселей")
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
