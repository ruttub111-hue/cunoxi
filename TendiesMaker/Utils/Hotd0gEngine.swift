// Ported from swiss-knife (https://github.com/werpon2k16/swiss-knife, AGPL-3.0),
// which is based on hotd0g by Simon Munch (lostfnm), GPL-3.0.
// Localization helper L() replaced with plain Russian strings; logging goes through logHandler.
import Darwin
import Foundation

enum Hotd0gOperationError: LocalizedError {
    case unsupportedPath(String)
    case connectionFailed
    case grantFailed(path: String, reason: String)
    case notReadable(String)
    case notWritable(String)
    case containerNotFound(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedPath(let path):
            return "hotd0g не поддерживает путь \(path). Доступны только Containers, Media и Library в домашнем каталоге mobile."
        case .connectionFailed:
            return "hotd0g не смог подключиться к системной службе «Быстрых команд». Убедитесь, что Siri и «Быстрые команды» включены, затем повторите попытку."
        case .grantFailed(let path, let reason):
            return "hotd0g не получил доступ к \(path). \(reason)"
        case .notReadable(let path):
            return "hotd0g получил ответ системы, но чтение \(path) по-прежнему недоступно. Операция остановлена."
        case .notWritable(let path):
            return "Доступ к \(path) открыт только для чтения. Запись отменена, системные файлы не изменены."
        case .containerNotFound(let name):
            return "Не удалось найти контейнер \(name) в поддерживаемых hotd0g каталогах. Сначала откройте соответствующий системный экран, чтобы iOS создала его данные."
        }
    }
}


enum Hotd0gEngine {
    /// Optional sink for human-readable progress lines. Called on the main thread.
    static var logHandler: ((String) -> Void)?

    private static let operationLock = NSRecursiveLock()
    private static var isConnected = false
    private static var grantedPaths = Set<String>()

    private static let privateContainersRoot = "/private/var/mobile/Containers"
    private static let privateMediaRoot = "/private/var/mobile/Media"
    private static let privateLibraryRoot = "/private/var/mobile/Library"
    private static let containerMetadataName = ".com.apple.mobile_container_manager.metadata.plist"

    static func isSupported(os: (major: Int, minor: Int, patch: Int)) -> Bool {
        if (15...26).contains(os.major) { return true }
        guard os.major == 27 else { return false }
        return os.minor < 3 || os.minor == 3
    }

    static var isReady: Bool {
        operationLock.lock()
        defer { operationLock.unlock() }
        return isConnected
    }

    static func normalizedPath(_ path: String) throws -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.hasPrefix("/") else {
            throw Hotd0gOperationError.unsupportedPath(path)
        }
        var canonical = URL(fileURLWithPath: trimmed).standardizedFileURL.path
        if canonical.hasPrefix("/var/") {
            canonical = "/private" + canonical
        }
        guard isAllowed(canonical) else {
            throw Hotd0gOperationError.unsupportedPath(path)
        }
        return canonical
    }

    static func withAccess<T>(
        path: String,
        createDir: Bool = false,
        requireWritable: Bool = true,
        body: (String) throws -> T
    ) throws -> T {
        operationLock.lock()
        defer { operationLock.unlock() }

        let canonical = try normalizedPath(path)
        try ensureAccess(to: canonical, createDir: createDir, requireWritable: requireWritable)
        return try body(canonical)
    }


    static func prepare() throws {
        operationLock.lock()
        defer { operationLock.unlock() }

        try connectIfNeeded()

        // Try to pre-grant /Library/Caches (needed for passcode theming).
        // On iOS 18.7+ and iOS 27.2+ Apple partially closed Library/Caches:
        // all three hotd0g routes are refused for that specific path while
        // /Library itself and other sub-paths remain open. When /Caches is
        // refused we still mark the engine as running — operations that
        // actually need that path will fall back gracefully at call time.
        do {
            try ensureAccess(
                to: privateLibraryRoot + "/Caches",
                createDir: false,
                requireWritable: true,
                forceGrant: true
            )
            log("hotd0g запущен: доступ к кэшу код-пароля подтверждён.")
        } catch Hotd0gOperationError.notReadable {
            // Library/Caches not reachable on this iOS build; engine is still
            // usable for containers and other Library paths.
            log("hotd0g запущен. Library/Caches недоступен на этой версии iOS, но операции с контейнерами и другими путями продолжат работу.")
        } catch Hotd0gOperationError.grantFailed {
            log("hotd0g запущен. Library/Caches недоступен на этой версии iOS, но операции с контейнерами и другими путями продолжат работу.")
        }
    }

    private static func containerIdentifier(at container: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(container, "com.apple.containermanager.identifier", &buffer, 511, 0, 0)
        if length > 0 {
            buffer[min(Int(length), 511)] = 0
            if let identifier = String(validatingUTF8: buffer), !identifier.isEmpty {
                return identifier
            }
        }

        let metadataURL = URL(fileURLWithPath: container).appendingPathComponent(containerMetadataName)
        guard let data = try? Data(contentsOf: metadataURL),
              let object = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let metadata = object as? [String: Any] else { return nil }
        return metadata["MCMMetadataIdentifier"] as? String
    }

    private static func discoveryCacheKey(
        exactBundleID: String?,
        bundleIDKeywords: [String],
        requiredRelativePath: String?
    ) -> String {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.werpon.swissknife"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let query = exactBundleID ?? bundleIDKeywords.joined(separator: ",")
        return "Hotd0gEngine.container.v2|\(bundleID)|\(os)|\(query)|\(requiredRelativePath ?? "")"
    }

    private static func cacheDiscoveredContainer(
        _ container: String,
        exactBundleID: String?,
        bundleIDKeywords: [String],
        requiredRelativePath: String?
    ) {
        UserDefaults.standard.set(
            container,
            forKey: discoveryCacheKey(
                exactBundleID: exactBundleID,
                bundleIDKeywords: bundleIDKeywords,
                requiredRelativePath: requiredRelativePath
            )
        )
    }

    private static func cachedContainer(
        exactBundleID: String?,
        bundleIDKeywords: [String],
        requiredRelativePath: String?,
        allowRequiredPathWithoutMetadata: Bool,
        roots: [String]
    ) -> String? {
        let defaults = UserDefaults.standard
        let key = discoveryCacheKey(
            exactBundleID: exactBundleID,
            bundleIDKeywords: bundleIDKeywords,
            requiredRelativePath: requiredRelativePath
        )
        guard let candidate = defaults.string(forKey: key),
              FileManager.default.fileExists(atPath: candidate) else { return nil }
        guard let canonical = try? normalizedPath(candidate) else {
            defaults.removeObject(forKey: key)
            return nil
        }
        let normalizedRoots = roots.compactMap { try? normalizedPath($0) }
        guard normalizedRoots.contains(where: { normalizedRoot in
            return canonical == normalizedRoot || canonical.hasPrefix(normalizedRoot + "/")
        }) else {
            defaults.removeObject(forKey: key)
            return nil
        }

        do {
            let matches = try withAccess(path: candidate, requireWritable: false) { accessible -> Bool in
                let hasRequiredPath = requiredRelativePath.map {
                    FileManager.default.fileExists(atPath: (accessible as NSString).appendingPathComponent($0))
                } ?? true
                if let identifier = containerIdentifier(at: accessible) {
                    if let exactBundleID { return identifier == exactBundleID }
                    if bundleIDKeywords.contains(where: { identifier.localizedCaseInsensitiveContains($0) }) {
                        return hasRequiredPath
                    }
                }
                return allowRequiredPathWithoutMetadata && hasRequiredPath
            }
            if matches { return candidate }
        } catch {

        }
        defaults.removeObject(forKey: key)
        return nil
    }

    static func findContainer(
        exactBundleID: String? = nil,
        bundleIDKeywords: [String] = [],
        requiredRelativePath: String? = nil,
        allowRequiredPathWithoutMetadata: Bool = false
    ) throws -> String {
        operationLock.lock()
        defer { operationLock.unlock() }

        let roots = [
            "/var/mobile/Containers/Data/Application",
            "/var/mobile/Containers/Data/InternalDaemon",
            "/var/mobile/Containers/Data/PluginKitPlugin"
        ]
        if let cached = cachedContainer(
            exactBundleID: exactBundleID,
            bundleIDKeywords: bundleIDKeywords,
            requiredRelativePath: requiredRelativePath,
            allowRequiredPathWithoutMetadata: allowRequiredPathWithoutMetadata,
            roots: roots
        ) {
            return cached
        }
        let fm = FileManager.default
        var lastError: Error?

        for root in roots {
            do {
                if let found = try withAccess(path: root, requireWritable: false, body: { accessibleRoot -> String? in
                    guard let names = try? fm.contentsOfDirectory(atPath: accessibleRoot) else { return nil }
                    for name in names.sorted() {
                        let container = (accessibleRoot as NSString).appendingPathComponent(name)
                        let hasRequiredPath = requiredRelativePath.map {
                            fm.fileExists(atPath: (container as NSString).appendingPathComponent($0))
                        } ?? false
                        if requiredRelativePath != nil && !hasRequiredPath { continue }

                        guard let identifier = containerIdentifier(at: container) else {


                            if allowRequiredPathWithoutMetadata && hasRequiredPath { return container }
                            continue
                        }
                        if let exactBundleID, identifier == exactBundleID { return container }
                        if exactBundleID == nil,
                           bundleIDKeywords.contains(where: { identifier.localizedCaseInsensitiveContains($0) }) {
                            return container
                        }
                    }
                    return nil
                }) {
                    cacheDiscoveredContainer(
                        found,
                        exactBundleID: exactBundleID,
                        bundleIDKeywords: bundleIDKeywords,
                        requiredRelativePath: requiredRelativePath
                    )
                    return found
                }
            } catch {
                lastError = error
            }
        }

        if let lastError {
            throw lastError
        }
        throw Hotd0gOperationError.containerNotFound(exactBundleID ?? bundleIDKeywords.joined(separator: ", "))
    }

    private static func isAllowed(_ canonical: String) -> Bool {
        [privateContainersRoot, privateMediaRoot, privateLibraryRoot].contains { root in
            canonical == root || canonical.hasPrefix(root + "/")
        }
    }

    private static func dictionary(_ value: [AnyHashable: Any]?) -> [String: Any] {
        (value as? [String: Any]) ?? [:]
    }

    private static func status(_ path: String) -> [String: Any] {
        dictionary(hd_status(path))
    }

    private static func boolValue(_ dictionary: [String: Any], key: String) -> Bool {
        (dictionary[key] as? NSNumber)?.boolValue ?? false
    }

    private static func connectIfNeeded() throws {
        guard !isConnected else { return }
        let result = dictionary(hd_connect())
        guard boolValue(result, key: "ok") else {
            throw Hotd0gOperationError.connectionFailed
        }
        isConnected = true
        log("Соединение hotd0g установлено. Проверяю фактический доступ к запрошенному пути.")
    }

    private static func hasUsableAccess(
        _ path: String,
        requireWritable: Bool
    ) -> Bool {
        let state = status(path)
        guard boolValue(state, key: "exists") else { return false }
        let isDirectory = boolValue(state, key: "isDir")
        let readable = boolValue(state, key: "readable") || (isDirectory && boolValue(state, key: "listable"))
        guard readable else { return false }
        return !requireWritable || boolValue(state, key: "writable")
    }

    private static func hasCachedGrant(for path: String) -> Bool {
        grantedPaths.contains { granted in
            path == granted || path.hasPrefix(granted + "/")
        }
    }

    private static func finishGrant(
        candidate: String,
        canonical: String,
        requireWritable: Bool
    ) -> Bool {
        if boolValue(status(canonical), key: "exists"),
           !hasUsableAccess(canonical, requireWritable: requireWritable) {
            return false
        }
        grantedPaths.insert(candidate)
        log("Доступ hotd0g подтверждён: \(canonical).")
        return true
    }

    private static func ensureAccess(
        to canonical: String,
        createDir: Bool,
        requireWritable: Bool,
        forceGrant: Bool = false
    ) throws {
        if !forceGrant {
            if hasUsableAccess(canonical, requireWritable: requireWritable) {
                return
            }
            if hasCachedGrant(for: canonical) {
                if !boolValue(status(canonical), key: "exists")
                    || hasUsableAccess(canonical, requireWritable: requireWritable) {
                    return
                }
            }
        }

        try connectIfNeeded()
        var lastReason = "Системная служба не выдала разрешение."
        var attempted = false

        for candidate in grantCandidates(for: canonical) {
            if !forceGrant,
               hasUsableAccess(candidate, requireWritable: requireWritable),
               finishGrant(candidate: candidate, canonical: canonical, requireWritable: requireWritable) {
                return
            }

            let candidateExists = boolValue(status(candidate), key: "exists")

            // PhotosFileProvider traversal. It reaches Containers, Media and
            // Library (including Library/Caches) on every supported iOS
            // version, and is the primary route on iOS 18+ where a plain
            // bookmark of a Library path is refused. Reference: WQFiles
            // wq_hd_try_photos().
            attempted = true
            let photosResult = dictionary(hd_photos_grant(candidate))
            if grantSucceeded(photosResult, candidate: candidate, requireWritable: requireWritable) {
                if finishGrant(candidate: candidate, canonical: canonical, requireWritable: requireWritable) {
                    return
                }
            } else {
                lastReason = localizedFailure(photosResult)
            }

            // A plain bookmark needs no FileProvider carrier on iOS 15-17.
            if candidateExists {
                let bookmarkResult = dictionary(hd_grant(candidate))
                if grantSucceeded(bookmarkResult, candidate: candidate, requireWritable: requireWritable) {
                    if finishGrant(candidate: candidate, canonical: canonical, requireWritable: requireWritable) {
                        return
                    }
                } else {
                    lastReason = localizedFailure(bookmarkResult)
                }

                // LocalStorage fid=<inode>. Some iOS 26/27 builds reject this
                // route, so it stays the last resort.
                let fidResult = dictionary(hd_fid_grant(candidate))
                if grantSucceeded(fidResult, candidate: candidate, requireWritable: requireWritable) {
                    if finishGrant(candidate: candidate, canonical: canonical, requireWritable: requireWritable) {
                        return
                    }
                } else {
                    lastReason = localizedFailure(fidResult)
                }
            }
        }

        let targetState = status(canonical)
        if boolValue(targetState, key: "exists") {
            let isDirectory = boolValue(targetState, key: "isDir")
            let readable = boolValue(targetState, key: "readable")
                || (isDirectory && boolValue(targetState, key: "listable"))
            if !readable {
                throw Hotd0gOperationError.notReadable(canonical)
            }
            if requireWritable && !boolValue(targetState, key: "writable") {
                throw Hotd0gOperationError.notWritable(canonical)
            }
        }

        if !attempted {
            throw Hotd0gOperationError.unsupportedPath(canonical)
        }
        throw Hotd0gOperationError.grantFailed(path: canonical, reason: lastReason)
    }

    private static func grantCandidates(for canonical: String) -> [String] {
        var result: [String] = []
        var current = canonical
        while isAllowed(current), !result.contains(current) {
            result.append(current)
            let parent = URL(fileURLWithPath: current).deletingLastPathComponent().path
            guard parent != current, isAllowed(parent) else { break }
            current = parent
        }
        return result
    }

    private static func grantSucceeded(
        _ result: [String: Any],
        candidate: String,
        requireWritable: Bool
    ) -> Bool {
        guard boolValue(result, key: "ok") else { return false }
        return hasUsableAccess(candidate, requireWritable: requireWritable)
    }

    private static func localizedFailure(_ result: [String: Any]) -> String {
        let stage = (result["stage"] as? String) ?? ""
        let state = (result["state"] as? String) ?? ""
        let detail = ((result["error"] as? String) ?? (result["detail"] as? String) ?? "").lowercased()

        if stage == "connect" { return Hotd0gOperationError.connectionFailed.localizedDescription }
        if stage == "timeout" || detail.contains("no reply") || detail.contains("timeout") {
            return "Системная служба не ответила вовремя. Повторите операцию, не сворачивая приложение."
        }
        if stage == "no-inode" || detail.contains("inode") {
            return "Система не смогла сопоставить путь с inode. Убедитесь, что файл или каталог уже существует, и повторите попытку."
        }
        if detail.contains("no carrier") || detail.contains("carrier bookmark") {
            return "Не удалось получить исходную закладку iCloud Drive, необходимую hotd0g. Войдите в iCloud и откройте «Файлы», затем повторите попытку."
        }
        if stage == "lstat" || stage == "bookmark" || detail.contains("no such file") {
            return "Путь не найден или пока скрыт песочницей. Сначала откройте соответствующий системный экран, чтобы iOS создала кэш."
        }
        if stage == "refused" || state == "refused" || detail.contains("denied") || detail.contains("not permitted") {
            return "Системная служба отклонила запрос. Возможно, эта сборка iOS уже закрывает уязвимость или не поддерживается выбранным маршрутом."
        }
        if detail.contains("path must be under") {
            return "Выбранный путь находится вне поддерживаемых hotd0g корней."
        }
        return "Системная служба не подтвердила доступ. Проверьте поддержку этой сборки iOS и повторите попытку."
    }

    private static func log(_ message: String) {
        if let handler = logHandler {
            if Thread.isMainThread { handler("[hotd0g] \(message)") }
            else { DispatchQueue.main.async { handler("[hotd0g] \(message)") } }
        } else {
            NSLog("[hotd0g] %@", message)
        }
    }
}
