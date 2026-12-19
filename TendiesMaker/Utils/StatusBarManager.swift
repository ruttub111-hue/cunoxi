// Status Bar: реальная замена названия оператора через бинарный файл
// /private/var/mobile/Library/SpringBoard/statusBarOverrides.
// Формат StatusBarOverrideData портирован из Nugget (leminlimez/Nugget, GPL-3.0);
// C-структура и обновление полей находятся в Hotd0gShim.m.
import Foundation
import Darwin

enum StatusBarError: LocalizedError {
    case engineNotStarted
    case emptyText
    case textTooLong(Int)
    case textHasNewline
    case writeFailed(String, String)
    case verificationFailed(String)
    case restoreIncomplete([String])

    var errorDescription: String? {
        switch self {
        case .engineNotStarted:
            return "Не удалось запустить hotd0g. Включи Siri и «Быстрые команды» и повтори."
        case .emptyText:
            return "Введи текст названия оператора."
        case .textTooLong(let limit):
            return "Слишком длинный текст: максимум \(limit) символов."
        case .textHasNewline:
            return "Текст должен быть в одну строку, без переносов."
        case .writeFailed(let path, let reason):
            return "Ошибка записи «\(path)»: \(reason)"
        case .verificationFailed(let path):
            return "Не удалось подтвердить запись «\(path)» после сохранения."
        case .restoreIncomplete(let failures):
            return "Не все файлы восстановлены: " + failures.joined(separator: "; ")
        }
    }
}

struct StatusBarApplyResult {
    let text: String?
    let summary: String
}

struct StatusBarState {
    let appliedText: String?
    let hasBackup: Bool
}

enum StatusBarText {
    static let maxLength = 99

    static func validate(_ raw: String) throws -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw StatusBarError.emptyText }
        guard text.count <= maxLength else { throw StatusBarError.textTooLong(maxLength) }
        guard !text.contains(where: { $0.isNewline }) else { throw StatusBarError.textHasNewline }
        return text
    }
}

private struct StatusBarManifest: Codable {
    var appliedText: String? = nil
    var hasBackup = false
    var originalExisted = false
}

final class StatusBarManager {
    static let shared = StatusBarManager()

    static let overridesDirectory = "/private/var/mobile/Library/SpringBoard"
    static let overridesName = "statusBarOverrides"
    static let overridesPath = overridesDirectory + "/" + overridesName

    private let lock = NSRecursiveLock()

    private var toolsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/StatusBar", isDirectory: true)
    }
    private var backupURL: URL {
        toolsDirectoryURL.appendingPathComponent("statusBarOverrides.original")
    }
    private var manifestURL: URL {
        toolsDirectoryURL.appendingPathComponent("manifest.json")
    }

    func currentState() -> StatusBarState {
        lock.lock()
        defer { lock.unlock() }
        let manifest = loadManifest()
        return StatusBarState(appliedText: manifest.appliedText, hasBackup: manifest.hasBackup)
    }

    /// Включает замену названия оператора. Сохраняет оригинальный файл только
    /// при первом применении, чтобы «выключить» возвращало исходное состояние.
    func applyCarrierName(_ rawText: String, onLog: (String) -> Void = { _ in }) throws -> StatusBarApplyResult {
        let text = try StatusBarText.validate(rawText)
        lock.lock()
        defer { lock.unlock() }

        try ensureEngine(onLog: onLog)
        var manifest = loadManifest()

        do {
            try Hotd0gEngine.withAccess(path: Self.overridesDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.overridesName)
                let fm = FileManager.default
                let existing = fm.fileExists(atPath: path) ? try? Data(contentsOf: URL(fileURLWithPath: path)) : nil

                if !manifest.hasBackup {
                    try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                    if let existing {
                        try existing.write(to: backupURL, options: .atomic)
                        manifest.originalExisted = true
                    } else {
                        manifest.originalExisted = false
                    }
                    manifest.hasBackup = true
                    try saveManifest(manifest)
                }

                guard let updated = hd_statusbar_set_carrier(existing, text) else {
                    throw StatusBarError.writeFailed(path, "не удалось сформировать данные")
                }
                do {
                    try updated.write(to: URL(fileURLWithPath: path), options: .atomic)
                } catch {
                    try updated.write(to: URL(fileURLWithPath: path), options: [])
                }
                guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)),
                      let saved = hd_statusbar_get_carrier(readBack), saved == text else {
                    throw StatusBarError.verificationFailed(path)
                }
            }
        } catch let error as StatusBarError {
            throw error
        } catch {
            throw StatusBarError.writeFailed(Self.overridesPath, error.localizedDescription)
        }

        manifest.appliedText = text
        try saveManifest(manifest)
        onLog("Записано название оператора «\(text)». Перезапускаю SpringBoard…")
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return StatusBarApplyResult(text: text, summary: "Название оператора «\(text)» применено. SpringBoard перезапускается…")
    }

    /// Выключает замену: возвращает сохранённый оригинальный statusBarOverrides
    /// либо удаляет созданный файл.
    func restore(onLog: (String) -> Void = { _ in }) throws -> StatusBarApplyResult {
        lock.lock()
        defer { lock.unlock() }

        var manifest = loadManifest()
        guard manifest.hasBackup else {
            manifest.appliedText = nil
            try? saveManifest(manifest)
            return StatusBarApplyResult(text: nil, summary: "Оригинал уже активен: резервной копии нет.")
        }

        try ensureEngine(onLog: onLog)
        do {
            try Hotd0gEngine.withAccess(path: Self.overridesDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.overridesName)
                let fm = FileManager.default
                if manifest.originalExisted {
                    let data = try Data(contentsOf: backupURL)
                    do {
                        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                    } catch {
                        try data.write(to: URL(fileURLWithPath: path), options: [])
                    }
                    guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)), readBack == data else {
                        throw StatusBarError.verificationFailed(path)
                    }
                } else if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                }
            }
        } catch let error as StatusBarError {
            throw error
        } catch {
            throw StatusBarError.restoreIncomplete(["\(Self.overridesPath): \(error.localizedDescription)"])
        }

        try? FileManager.default.removeItem(at: backupURL)
        manifest = StatusBarManifest()
        try? saveManifest(manifest)
        onLog("Оригинальный statusBarOverrides восстановлен. Перезапускаю SpringBoard…")
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return StatusBarApplyResult(text: nil, summary: "Оригинальное название оператора восстановлено. SpringBoard перезапускается…")
    }

    private func loadManifest() -> StatusBarManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(StatusBarManifest.self, from: data) else {
            return StatusBarManifest()
        }
        return manifest
    }

    private func saveManifest(_ manifest: StatusBarManifest) throws {
        try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func ensureEngine(onLog: (String) -> Void) throws {
        if !Hotd0gEngine.isReady {
            onLog("Запуск hotd0g…")
            do { try Hotd0gEngine.prepare() } catch { throw StatusBarError.engineNotStarted }
        }
        guard Hotd0gEngine.isReady else { throw StatusBarError.engineNotStarted }
    }
}
