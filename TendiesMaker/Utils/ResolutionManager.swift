// Ported from swiss-knife (https://github.com/werpon2k16/swiss-knife, AGPL-3.0),
// Features/Resolution/ResolutionManager.swift + Core/System/Respring.swift.
// Adapted for TendiesMaker: Russian strings inline, hotd0g start is handled by
// the caller, jailbreak/root mode is not included, and the display stack crash
// helpers live in Hotd0gShim.m instead of Swift/posix_spawn.
//
// Screen resolution override ("Custom Display") for the hotd0g engine.
// Writes canvas_width / canvas_height to
// /private/var/mobile/Library/Preferences/com.apple.iokit.IOMobileGraphicsFamily.plist
// and restarts the display stack so SpringBoard picks the new canvas size.
import Foundation
import Darwin

struct ResolutionSize: Equatable {
    static let widthRange = 320...4096
    static let heightRange = 480...4096

    let width: Int
    let height: Int

    var isValid: Bool {
        Self.widthRange.contains(width) && Self.heightRange.contains(height)
    }

    var label: String {
        "\(width) × \(height)"
    }
}

/// Built-in display presets (pixel sizes of common iPhones, portrait).
struct DisplayPreset: Identifiable, Hashable {
    let name: String
    let width: Int
    let height: Int

    var id: String { "\(width)x\(height)" }
    var label: String { "\(width) × \(height)" }

    static let catalog: [DisplayPreset] = [
        DisplayPreset(name: "iPhone SE", width: 750, height: 1334),
        DisplayPreset(name: "iPhone XR / 11", width: 828, height: 1792),
        DisplayPreset(name: "iPhone 12 / 13 mini", width: 1080, height: 2340),
        DisplayPreset(name: "iPhone X / XS / 11 Pro", width: 1125, height: 2436),
        DisplayPreset(name: "iPhone 12 / 13 / 14", width: 1170, height: 2532),
        DisplayPreset(name: "iPhone 14 Pro / 15 / 15 Pro / 16", width: 1179, height: 2556),
        DisplayPreset(name: "iPhone 16 Pro / 17 / 17 Pro", width: 1206, height: 2622),
        DisplayPreset(name: "iPhone 8 Plus", width: 1242, height: 2208),
        DisplayPreset(name: "iPhone XS Max / 11 Pro Max", width: 1242, height: 2688),
        DisplayPreset(name: "iPhone 14 Plus", width: 1284, height: 2778),
        DisplayPreset(name: "iPhone 14 Pro Max / 15 Plus / 15 Pro Max / 16 Plus", width: 1290, height: 2796),
        DisplayPreset(name: "iPhone 16 Pro Max / 17 Pro Max", width: 1320, height: 2868)
    ].sorted { lhs, rhs in
        let lhsPixels = lhs.width * lhs.height
        let rhsPixels = rhs.width * rhs.height
        if lhsPixels != rhsPixels { return lhsPixels < rhsPixels }
        if lhs.width != rhs.width { return lhs.width < rhs.width }
        return lhs.height < rhs.height
    }
}

enum ResolutionManagerError: LocalizedError {
    case engineNotStarted
    case invalidBounds
    case verificationFailed
    case invalidPlist(String)
    case ioFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .engineNotStarted:
            return "Движок hotd0g не запущен. Открой экран код-пароля и нажми «Применить код-пароль» один раз, затем повтори."
        case .invalidBounds:
            return "Разрешение вне безопасных границ (ширина 320–4096 px, высота 480–4096 px)."
        case .verificationFailed:
            return "Переопределение разрешения не удалось подтвердить после записи."
        case .invalidPlist(let path):
            return "Не удалось декодировать список свойств по пути «\(path)»."
        case .ioFailed(let path, let reason):
            return "Ошибка ввода-вывода для «\(path)»: \(reason)"
        }
    }
}

final class ResolutionManager {
    static let shared = ResolutionManager()

    static let domain = "com.apple.iokit.IOMobileGraphicsFamily"
    static let prefsDirectory = "/private/var/mobile/Library/Preferences"
    static let prefsPlistName = "com.apple.iokit.IOMobileGraphicsFamily.plist"
    static let backupPlistName = "com.apple.iokit.IOMobileGraphicsFamily.native.plist"
    static let widthKey = "canvas_width"
    static let heightKey = "canvas_height"

    private let lock = NSRecursiveLock()

    // MARK: - Engine availability

    static var isReady: Bool {
        Hotd0gEngine.isReady
    }

    // MARK: - Reading

    /// Returns the currently written override, or nil when the system uses its
    /// native canvas size.
    func currentOverride() throws -> ResolutionSize? {
        lock.lock()
        defer { lock.unlock() }

        return try withPreferencesAccess(requireWritable: false) { prefsDir in
            let plistPath = (prefsDir as NSString).appendingPathComponent(Self.prefsPlistName)
            return try readSize(at: plistPath)
        }
    }

    // MARK: - Writing

    func setResolution(
        width: Int,
        height: Int,
        nativeWidth: Int,
        nativeHeight: Int,
        onLog: (String) -> Void = { _ in }
    ) throws {
        let size = ResolutionSize(width: width, height: height)
        guard size.isValid else {
            throw ResolutionManagerError.invalidBounds
        }

        lock.lock()
        defer { lock.unlock() }

        guard Self.isReady else {
            throw ResolutionManagerError.engineNotStarted
        }

        try withPreferencesAccess(requireWritable: true) { prefsDir in
            let fm = FileManager.default
            let backupPath = (prefsDir as NSString).appendingPathComponent(Self.backupPlistName)
            let plistPath = (prefsDir as NSString).appendingPathComponent(Self.prefsPlistName)

            // 1. Keep a native backup plist the first time, so the original
            //    dimensions are always recorded on disk.
            if !fm.fileExists(atPath: backupPath) {
                let backup: [String: Any] = [
                    Self.widthKey: nativeWidth,
                    Self.heightKey: nativeHeight
                ]
                if let backupData = try? PropertyListSerialization.data(fromPropertyList: backup, format: .binary, options: 0) {
                    try? backupData.write(to: URL(fileURLWithPath: backupPath), options: .atomic)
                    onLog("Бэкап нативного разрешения: \(nativeWidth) × \(nativeHeight) px.")
                }
            }

            // 2. Write the custom resolution plist.
            if fm.fileExists(atPath: plistPath) {
                try? fm.removeItem(atPath: plistPath)
            }

            let dict: [String: Any] = [
                Self.widthKey: width,
                Self.heightKey: height
            ]
            let data: Data
            do {
                data = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
            } catch {
                throw ResolutionManagerError.ioFailed(plistPath, error.localizedDescription)
            }

            do {
                try data.write(to: URL(fileURLWithPath: plistPath), options: .atomic)
            } catch {
                do {
                    try data.write(to: URL(fileURLWithPath: plistPath), options: [])
                } catch {
                    throw ResolutionManagerError.ioFailed(plistPath, error.localizedDescription)
                }
            }

            guard let saved = try? readSize(at: plistPath), saved == size else {
                throw ResolutionManagerError.verificationFailed
            }
            onLog("Записано: \(size.label) px (нативный бэкап подготовлен).")
        }

        _ = Self.updatePreferencesCache(width: width, height: height)
        Self.flushPreferencesCache(onLog: onLog)
        onLog("Сохранено: \(size.label) px.")
    }

    func resetResolution(onLog: (String) -> Void = { _ in }) throws {
        lock.lock()
        defer { lock.unlock() }

        guard Self.isReady else {
            throw ResolutionManagerError.engineNotStarted
        }

        let fm = FileManager.default
        try withPreferencesAccess(requireWritable: true) { prefsDir in
            let plistPath = (prefsDir as NSString).appendingPathComponent(Self.prefsPlistName)
            if fm.fileExists(atPath: plistPath) {
                try fm.removeItem(atPath: plistPath)
            }
            let backupPath = (prefsDir as NSString).appendingPathComponent(Self.backupPlistName)
            if fm.fileExists(atPath: backupPath) {
                try? fm.removeItem(atPath: backupPath)
            }
        }

        _ = Self.updatePreferencesCache(width: nil, height: nil)
        Self.flushPreferencesCache(onLog: onLog)
        onLog("Сброшено до нативного разрешения.")
    }

    // MARK: - Applying

    /// Flushes preferences, crashes the display/backboard XPC services and
    /// terminates SpringBoard so the system reloads the canvas size.
    static func applyDisplayStack(onLog: (String) -> Void = { _ in }) {
        flushPreferencesCache(onLog: onLog)
        usleep(200_000)

        let displayServices = [
            "com.apple.backboard.hid.services",
            "com.apple.backboard.hid-services.xpc",
            "com.apple.backboard.display.services",
            "com.apple.iohideventsystem",
            "com.apple.backboard.TouchDeliveryPolicyServer"
        ]
        for service in displayServices {
            crashService(service, onLog: onLog)
        }
        usleep(400_000)

        killProcess("SpringBoard", signal: "-9", onLog: onLog)
        onLog("Системные службы дисплея перезапущены.")
    }

    static func flushPreferencesCache(onLog: (String) -> Void = { _ in }) {
        let services = [
            "com.apple.cfprefsd.daemon",
            "com.apple.cfprefsd.agent",
            "com.apple.cfprefsd.xpc.daemon",
            "com.apple.cfprefsd.xpc.agent"
        ]
        for service in services {
            crashService(service, onLog: onLog)
        }

        killProcess("cfprefsd", signal: "-9", onLog: onLog)
        usleep(800_000)
    }

    /// Tool-only respring request. A sandboxed app cannot rely on killall being installed
    /// or permitted; display resolution keeps its separate existing applyDisplayStack path.
    static func restartSpringBoard(onLog: (String) -> Void = { _ in }) {
        onLog("Запрошен respring через окно приложения (без зависимости от killall).")
        Task { @MainActor in ToolRespringService.shared.request() }
    }

    // MARK: - CFPreferences

    @discardableResult
    private static func updatePreferencesCache(width: Int?, height: Int?) -> Bool {
        let widthValue: CFPropertyList? = width.map { NSNumber(value: $0) }
        let heightValue: CFPropertyList? = height.map { NSNumber(value: $0) }

        CFPreferencesSetValue(widthKey as CFString, widthValue, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSetValue(heightKey as CFString, heightValue, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)

        return CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    // MARK: - File access

    private func withPreferencesAccess<T>(requireWritable: Bool, _ body: (String) throws -> T) throws -> T {
        guard Hotd0gEngine.isReady else {
            throw ResolutionManagerError.engineNotStarted
        }
        return try Hotd0gEngine.withAccess(
            path: Self.prefsDirectory,
            createDir: true,
            requireWritable: requireWritable
        ) { accessibleDir in
            try body(accessibleDir)
        }
    }

    private func readSize(at path: String) throws -> ResolutionSize? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any],
              let width = (dict[Self.widthKey] as? NSNumber)?.intValue,
              let height = (dict[Self.heightKey] as? NSNumber)?.intValue else {
            return nil
        }
        return ResolutionSize(width: width, height: height)
    }

    // MARK: - System services

    private static func crashService(_ name: String, onLog: (String) -> Void) {
        name.withCString { pointer in
            hd_xpc_crash_service(pointer)
        }
        onLog("XPC: сброшена служба \(name).")
    }

    private static func killProcess(_ name: String, signal: String, onLog: (String) -> Void) {
        name.withCString { namePointer in
            signal.withCString { signalPointer in
                hd_kill_process(namePointer, signalPointer)
            }
        }
        onLog("Процесс \(name) получил сигнал \(signal).")
    }
}
