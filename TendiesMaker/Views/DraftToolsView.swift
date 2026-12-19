import SwiftUI

@MainActor
final class StatusBarToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []

    func apply(enabled: Bool, text: String) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Подготовка hotd0g…"
        logLines.removeAll()
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                let result: StatusBarApplyResult
                if enabled {
                    result = try StatusBarManager.shared.applyCarrierName(text, onLog: log)
                } else {
                    result = try StatusBarManager.shared.restore(onLog: log)
                }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
}

/// Модель встроенного терминала Therminal.
@MainActor
final class TherminalToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var isRunningCommand = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []
    @Published var terminalEnabled = false
    @Published var workingDirectory = TherminalManager.homePath
    @Published var commandInput = ""
    @Published var transcript: [String] = []

    private static let welcome = "Therminal — встроенный терминал. Введи help для списка команд."

    init() {
        terminalEnabled = TherminalManager.shared.isEnabled
        if terminalEnabled {
            transcript = [Self.welcome]
        }
    }

    var prompt: String { "mobile:\(workingDirectory.replacingOccurrences(of: "/private/var/mobile", with: "~"))$" }

    /// Включает или выключает терминал (реальное состояние сохраняется в UserDefaults).
    func apply(enabled: Bool) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        logLines.removeAll()
        do {
            try TherminalManager.shared.apply(enabled: enabled, onLog: { [weak self] line in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.logLines.append(line)
                        if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    }
                }
            })
            terminalEnabled = enabled
            workingDirectory = TherminalManager.homePath
            if enabled {
                transcript = [Self.welcome]
                statusLine = "Терминал включён"
                summary = "Терминал включён. Respring запрошен; после него снова открой приложение."
            } else {
                transcript = []
                commandInput = ""
                statusLine = "Терминал выключен"
                summary = "Терминал выключен, сессия завершена. Respring запрошен."
            }
        } catch {
            errorMessage = error.localizedDescription
            statusLine = "Ошибка"
        }
        isBusy = false
    }

    func runCommand() {
        guard terminalEnabled, !isRunningCommand else { return }
        let raw = commandInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        commandInput = ""
        transcript.append("\(prompt) \(raw)")
        if transcript.count > 300 { transcript.removeFirst(transcript.count - 300) }
        isRunningCommand = true
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var output = ""
            var closed = false
            do {
                let result = try TherminalManager.shared.execute(raw, onLog: log)
                output = result.output
                closed = result.closesTerminal
                if closed { output = "Нажми «Применить», чтобы выключить терминал." }
            } catch {
                output = "Ошибка: \(error.localizedDescription)"
            }
            let directory = TherminalManager.shared.currentDirectory
            let isEnabled = TherminalManager.shared.isEnabled
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRunningCommand = false
                    self.workingDirectory = directory
                    if output == "__CLEAR__" {
                        self.transcript.removeAll()
                    } else if !output.isEmpty {
                        self.transcript.append(output)
                    }
                    if self.transcript.count > 300 { self.transcript.removeFirst(self.transcript.count - 300) }
                    if closed || !isEnabled {
                        self.terminalEnabled = TherminalManager.shared.isEnabled
                    }
                }
            }
        }
    }
}

@MainActor
final class DynamicIslandToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []

    func apply(suppress: Bool) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Подготовка hotd0g…"
        logLines.removeAll()
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                let result = try DynamicIslandManager.shared.apply(suppress: suppress, onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
}

struct StatusBarDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.statusbar.carrier.enabled") private var enabled = false
    @AppStorage("draft.statusbar.carrier.text") private var carrierText = ""
    @StateObject private var model = StatusBarToolModel()
    @FocusState private var editing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DraftToolScreen(
            title: "Status Bar",
            icon: "antenna.radiowaves.left.and.right",
            onClose: onClose,
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: {
                editing = false
                model.apply(enabled: enabled, text: carrierText)
            }
        ) {
            VStack(alignment: .leading, spacing: 18) {
                Toggle(isOn: $enabled) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Название оператора").font(.system(size: 17, weight: .semibold))
                        Text("Свой текст в строке состояния").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }.tint(Color(white: 0.45)).disabled(model.isBusy)
                if enabled {
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Текст оператора").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        TextField("Введи текст, символы или эмоджи", text: $carrierText, axis: .vertical)
                            .lineLimit(1...3).keyboardType(.default).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().focused($editing).disabled(model.isBusy)
                            .font(.system(size: 16)).padding(14)
                            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 15))
                            .accessibilityLabel("Название оператора")
                        Text("Можно использовать буквы, символы и эмоджи. До \(StatusBarText.maxLength) символов.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }.transition(.opacity.combined(with: .move(edge: .top)))
                }
                Text(enabled ? "«Применить» запишет текст в системный statusBarOverrides и перезапустит SpringBoard." : "«Применить» вернёт оригинальное название оператора и перезапустит SpringBoard.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(20).forgeSurface()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: enabled)
                .onChange(of: enabled) { _, isOn in if !isOn { editing = false } }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { editing = false }
            }
        }
    }
}

struct TherminalDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.therminal.enabled") private var enabled = false
    @StateObject private var model = TherminalToolModel()
    @FocusState private var commandFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DraftToolScreen(
            title: "Therminal",
            icon: "terminal",
            onClose: onClose,
            isBusy: model.isBusy || model.isRunningCommand,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: {
                commandFocused = false
                model.apply(enabled: enabled)
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Therminal on", isOn: $enabled)
                    .font(.system(size: 17, weight: .semibold)).tint(Color(white: 0.45))
                    .disabled(model.isBusy)
                Text(enabled ? "«Применить» включает встроенный терминал приложения: команды ls, cat, cd, pwd, echo, uname, respring и другие." : "«Применить» выключает терминал и завершает его сессию. Включённый ранее терминал остаётся доступным, пока переключатель включён.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(20).forgeSurface()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: enabled)

            if model.terminalEnabled {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("Терминал включён").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if model.terminalEnabled && !enabled {
                            Text("переключатель выключен").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(model.transcript.enumerated()), id: \.offset) { index, line in
                                    Text(line.isEmpty ? " " : line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(line.hasPrefix("mobile:") ? Color.green : Color.white.opacity(0.88))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(index)
                                }
                                if model.isRunningCommand {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.mini).tint(.white)
                                        Text("выполняется…").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                                    }
                                }
                            }.padding(12)
                        }
                        .frame(minHeight: 180, maxHeight: 300)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                        .onChange(of: model.transcript.count) { _, _ in
                            if let last = model.transcript.indices.last {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
                                    proxy.scrollTo(last, anchor: .bottom)
                                }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Text(model.prompt)
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.green)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        TextField("Команда", text: $model.commandInput)
                            .font(.system(size: 12, design: .monospaced))
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .submitLabel(.send).focused($commandFocused)
                            .onSubmit { model.runCommand() }
                            .disabled(model.isRunningCommand)
                        Button {
                            commandFocused = false
                            model.runCommand()
                        } label: {
                            Image(systemName: "return").font(.system(size: 14, weight: .semibold))
                                .frame(width: 36, height: 34)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(.plain).disabled(model.isRunningCommand || model.commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel("Выполнить команду")
                    }
                    Text("Команды с файлами работают через hotd0g в /private/var/mobile/Library, Media и Containers.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }.padding(18).forgeSurface()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { commandFocused = false }
            }
        }
    }
}

struct DynamicIslandDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.dynamicisland.suppress") private var suppress = false
    @StateObject private var model = DynamicIslandToolModel()

    var body: some View {
        DraftToolScreen(
            title: "Dynamic Island",
            icon: "capsule.portrait",
            onClose: onClose,
            warning: "Есть риск бутлупа. Использовать на свой страх и риск!",
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: { model.apply(suppress: suppress) }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Отключить Dynamic Island", isOn: $suppress)
                    .font(.system(size: 17, weight: .semibold)).tint(Color(white: 0.45))
                    .disabled(model.isBusy)
                Text(suppress ? "«Применить» записывает SBSuppressDynamicIslandCompletely = true в com.apple.springboard.plist и перезапускает SpringBoard." : "«Применить» возвращает оригинальный com.apple.springboard.plist и включает Dynamic Island обратно.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(20).forgeSurface()
        }
    }
}

private struct DraftToolScreen<Content: View>: View {
    let title: String
    let icon: String
    let onClose: () -> Void
    let warning: String?
    let isBusy: Bool
    let statusLine: String
    let summary: String?
    let errorMessage: String?
    let logLines: [String]
    let onApply: () -> Void
    let content: Content
    @State private var respringMessage: String?

    init(
        title: String,
        icon: String,
        onClose: @escaping () -> Void,
        warning: String? = nil,
        isBusy: Bool = false,
        statusLine: String = "",
        summary: String? = nil,
        errorMessage: String? = nil,
        logLines: [String] = [],
        onApply: @escaping () -> Void = {},
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.onClose = onClose
        self.warning = warning
        self.isBusy = isBusy
        self.statusLine = statusLine
        self.summary = summary
        self.errorMessage = errorMessage
        self.logLines = logLines
        self.onApply = onApply
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 16) {
                        Image(systemName: icon).font(.system(size: 31, weight: .light))
                            .frame(width: 64, height: 64).forgeSurface(radius: 21).accessibilityHidden(true)
                        Text(title).font(.system(size: 34, weight: .bold)).tracking(-1)
                    }
                    content
                    if isBusy || summary != nil || errorMessage != nil || !logLines.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            if isBusy {
                                HStack(spacing: 10) {
                                    ProgressView().tint(.white)
                                    Text(statusLine.isEmpty ? "Выполняю…" : statusLine)
                                        .font(.system(size: 12)).foregroundStyle(.secondary)
                                }
                            }
                            if let summary {
                                Label(summary, systemImage: "checkmark.circle").font(.system(size: 12))
                            }
                            if let errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle")
                                    .font(.system(size: 12)).textSelection(.enabled)
                            }
                            if !logLines.isEmpty {
                                DisclosureGroup("Журнал операции") {
                                    Text(logLines.joined(separator: "\n"))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary).textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                                }.font(.system(size: 12, weight: .medium))
                            }
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).forgeSurface()
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.scrollDismissesKeyboard(.interactively)
                .background(Color.black.ignoresSafeArea())
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 12) {
                        Button(action: onApply) {
                            HStack {
                                if isBusy { ProgressView().tint(.black) }
                                Text(isBusy ? "Выполняется…" : "Применить").font(.system(size: 16, weight: .semibold))
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold))
                            }.foregroundStyle(.black).padding(18).frame(maxWidth: .infinity)
                                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                                .opacity(isBusy ? 0.5 : 1)
                        }.buttonStyle(.plain).disabled(isBusy)
                        if let warning {
                            Text(warning).font(.system(size: 12, weight: .medium)).foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.padding(20).background(.black.opacity(0.97))
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.black, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onClose) {
                            Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                                .frame(width: 34, height: 34).background(.white.opacity(0.08), in: Circle())
                        }.disabled(isBusy).accessibilityLabel("Назад")
                    }
                }
        }.tint(.white)
            .onReceive(NotificationCenter.default.publisher(for: .toolRespringUnconfirmed)) { notification in
                respringMessage = notification.userInfo?["message"] as? String
            }
            .alert("Respring", isPresented: Binding(get: { respringMessage != nil }, set: { if !$0 { respringMessage = nil } })) {
                Button("ОК") { respringMessage = nil }
            } message: { Text(respringMessage ?? "") }
    }
}
