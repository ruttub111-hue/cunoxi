// Dynamic Island: реальное отключение через SpringBoard-ключ
// SBSuppressDynamicIslandCompletely (ключ из Nugget / Facet, GPL-3.0).
// Файл: /private/var/mobile/Library/Preferences/com.apple.springboard.plist.
// При включении оригинал сохраняется в контейнере приложения; при выключении
// возвращается. После записи перезапускается SpringBoard.
import Foundation

enum DynamicIslandError: LocalizedError {
    case engineNotStarted
    case invalidPlist(String)
    case writeFailed(String, String)
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .engineNotStarted:
            return "Не удалось запустить hotd0g. Включи Siri и «Быстрые команды» и повтори."
        case .invalidPlist(let path):
            return "Не удалось прочитать «\(path)»."
        case .writeFailed(let path, let reason):
            return "Ошибка записи «\(path)»: \(reason)"
        case .verificationFailed:
            return "Не удалось подтвердить запись настройки Dynamic Island."
        }
    }
}

struct DynamicIslandApplyResult {
    let suppressed: Bool
    let summary: String
}

private struct DynamicIslandManifest: Codable {
    var applied = false
    var hasBackup = false
    var originalExisted = false
}

final class DynamicIslandManager {
    static let shared = DynamicIslandManager()

    static let prefsDirectory = "/private/var/mobile/Library/Preferences"
    static let plistName = "com.apple.springboard.plist"
    static let plistPath = prefsDirectory + "/" + plistName
    static let suppressKey = "SBSuppressDynamicIslandCompletely"

    private let lock = NSRecursiveLock()

    private var toolsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/DynamicIsland", isDirectory: true)
    }
    private var backupURL: URL {
        toolsDirectoryURL.appendingPathComponent("com.apple.springboard.plist.original")
    }
    private var manifestURL: URL {
        toolsDirectoryURL.appendingPathComponent("manifest.json")
    }

    /// `true` — Dynamic Island сейчас отключён нашим применением.
    var isSuppressed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return loadManifest().applied
    }

    func apply(suppress: Bool, onLog: (String) -> Void = { _ in }) throws -> DynamicIslandApplyResult {
        lock.lock()
        defer { lock.unlock() }
        try ensureEngine(onLog: onLog)

        if suppress {
            var manifest = loadManifest()
            do {
                try Hotd0gEngine.withAccess(path: Self.prefsDirectory, createDir: true, requireWritable: true) { dir in
                    let path = (dir as NSString).appendingPathComponent(Self.plistName)
                    let fm = FileManager.default
                    let existed = fm.fileExists(atPath: path)
                    var dict: [String: Any] = [:]

                    if existed {
                        let data = try Data(contentsOf: URL(fileURLWithPath: path))
                        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
                              let existing = object as? [String: Any] else {
                            throw DynamicIslandError.invalidPlist(path)
                        }
                        dict = existing
                        if !manifest.hasBackup {
                            try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                            try data.write(to: backupURL, options: .atomic)
                        }
                    } else if !manifest.hasBackup {
                        try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                    }
                    if !manifest.hasBackup {
                        manifest.hasBackup = true
                        manifest.originalExisted = existed
                        try saveManifest(manifest)
                    }

                    dict[Self.suppressKey] = true
                    let out: Data
                    do {
                        out = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
                    } catch {
                        throw DynamicIslandError.writeFailed(path, error.localizedDescription)
                    }
                    do {
                        try out.write(to: URL(fileURLWithPath: path), options: .atomic)
                    } catch {
                        try out.write(to: URL(fileURLWithPath: path), options: [])
                    }
                    guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)),
                          let object = try? PropertyListSerialization.propertyList(from: readBack, options: [], format: nil),
                          let saved = object as? [String: Any],
                          (saved[Self.suppressKey] as? NSNumber)?.boolValue == true else {
                        throw DynamicIslandError.verificationFailed
                    }
                    onLog("SpringBoard: \(Self.suppressKey) = true")
                }
            } catch let error as DynamicIslandError {
                throw error
            } catch {
                throw DynamicIslandError.writeFailed(Self.plistPath, error.localizedDescription)
            }
            manifest.applied = true
            try saveManifest(manifest)
            onLog("Dynamic Island отключён. Перезапускаю SpringBoard…")
            ResolutionManager.restartSpringBoard(onLog: onLog)
            return DynamicIslandApplyResult(suppressed: true, summary: "Dynamic Island отключён. SpringBoard перезапускается…")
        }

        var manifest = loadManifest()
        guard manifest.hasBackup else {
            manifest.applied = false
            try? saveManifest(manifest)
            return DynamicIslandApplyResult(suppressed: false, summary: "Dynamic Island уже включён: резервной копии нет.")
        }
        do {
            try Hotd0gEngine.withAccess(path: Self.prefsDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.plistName)
                let fm = FileManager.default
                if manifest.originalExisted {
                    let data = try Data(contentsOf: backupURL)
                    do {
                        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                    } catch {
                        try data.write(to: URL(fileURLWithPath: path), options: [])
                    }
                    guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)), readBack == data else {
                        throw DynamicIslandError.verificationFailed
                    }
                } else if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                }
                onLog("Оригинальный com.apple.springboard.plist восстановлен.")
            }
        } catch let error as DynamicIslandError {
            throw error
        } catch {
            throw DynamicIslandError.writeFailed(Self.plistPath, error.localizedDescription)
        }
        try? FileManager.default.removeItem(at: backupURL)
        manifest = DynamicIslandManifest()
        try? saveManifest(manifest)
        onLog("Dynamic Island снова включён. Перезапускаю SpringBoard…")
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return DynamicIslandApplyResult(suppressed: false, summary: "Dynamic Island снова включён. SpringBoard перезапускается…")
    }

    private func loadManifest() -> DynamicIslandManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(DynamicIslandManifest.self, from: data) else {
            return DynamicIslandManifest()
        }
        return manifest
    }

    private func saveManifest(_ manifest: DynamicIslandManifest) throws {
        try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func ensureEngine(onLog: (String) -> Void) throws {
        if !Hotd0gEngine.isReady {
            onLog("Запуск hotd0g…")
            do { try Hotd0gEngine.prepare() } catch { throw DynamicIslandError.engineNotStarted }
        }
        guard Hotd0gEngine.isReady else { throw DynamicIslandError.engineNotStarted }
    }
}
