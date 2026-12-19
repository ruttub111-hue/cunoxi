import CoreGraphics
import Foundation

/// Результат установки обоев в PosterBoard через hotd0g.
struct PasscodeWallpaperInstallResult {
    var installed = false
    var posterOpened = false
    var descriptorPath: String?
    var posterID: Int?
    var steps: [String] = []
    var errorMessage: String?
}

/// Устанавливает новые обои как отдельный descriptor в хранилище PosterBoard
/// (`PRBPosterExtensionDataStore/<версия>/Extensions/…CollectionsPoster/descriptors/<UUID>`).
/// Работает через hotd0g-доступ: `Hotd0gEngine.withAccess` открывает песочницу для нужного
/// каталога, после чего файлы пишутся обычным FileManager и проверяются чтением.
/// Существующие обои не перезаписываются — добавляется новый элемент галереи.
enum PasscodeWallpaperInstaller {
    private static let storeRelativePath = "Library/Application Support/PRBPosterExtensionDataStore"
    private static let extensionName = "com.apple.WallpaperKit.CollectionsPoster"
    private static let standaloneStorePath = "/private/var/mobile/Library/Application Support/PosterBoard/PRBPosterExtensionDataStore"
    private static let applicationsRoot = "/private/var/mobile/Containers/Data/Application"

    static func install(lockPNG: Data, homePNG: Data? = nil, motion: WallpaperMotion? = nil, pixelSize: CGSize, name: String = "Tendies Maker",
                        onStep: (String) -> Void) -> PasscodeWallpaperInstallResult {
        var result = PasscodeWallpaperInstallResult()
        func step(_ line: String) {
            result.steps.append(line)
            onStep(line)
        }

        guard let poster = PasscodePosterBuilder.make(lockPNG: lockPNG, homePNG: homePNG, motion: motion, pixelSize: pixelSize, name: name) else {
            let message = "Не удалось собрать пакет обоев для PosterBoard."
            result.errorMessage = message
            step(message)
            return result
        }
        return installPosters([poster], onStep: onStep)
    }

    private static let installLock = NSRecursiveLock()
    static func installPosters(_ posters: [PasscodePoster], onStep: (String) -> Void) -> PasscodeWallpaperInstallResult {
        installLock.lock(); defer { installLock.unlock() }
        var result = PasscodeWallpaperInstallResult()
        func step(_ text: String) { result.steps.append(text); onStep(text) }
        do {
            guard !posters.isEmpty else { throw MediaError.encoding }
            let root = try findDescriptorsDirectory(onStep: step)
            try Hotd0gEngine.withAccess(path: root, createDir: false, requireWritable: true) { accessible in
                let fm = FileManager.default
                var created: [String] = []
                var registered = try ManagedPosterRegistry.load()
                do {
                    for poster in posters {
                        guard let uuid = UUID(uuidString: poster.folderName) else { throw MediaError.encoding }
                        let name = uuid.uuidString.uppercased()
                        let staging = (accessible as NSString).appendingPathComponent(".tendies-staging-" + name)
                        let target = (accessible as NSString).appendingPathComponent(name)
                        guard !fm.fileExists(atPath: staging), !fm.fileExists(atPath: target) else {
                            throw TendiesArchiveError.invalid("Такой постер уже существует. Повтори импорт.")
                        }
                        try fm.createDirectory(atPath: staging, withIntermediateDirectories: false)
                        created.append(staging)
                        for file in poster.files {
                            let relative = try TendiesArchive.normalizedPath(file.path)
                            let path = (staging as NSString).appendingPathComponent(relative)
                            try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                            try file.data.write(to: URL(fileURLWithPath: path), options: .atomic)
                        }
                        for file in poster.files {
                            let relative = try TendiesArchive.normalizedPath(file.path)
                            let path = (staging as NSString).appendingPathComponent(relative)
                            guard try Data(contentsOf: URL(fileURLWithPath: path)) == file.data else { throw MediaError.encoding }
                        }
                        // Publish only the complete descriptor; no unrelated descriptor is overwritten.
                        try fm.moveItem(atPath: staging, toPath: target)
                        created.removeAll { $0 == staging }; created.append(target)
                        registered.append(ManagedPosterRegistry.Record(folder: name, title: poster.displayName))
                        if result.descriptorPath == nil { result.descriptorPath = target; result.posterID = poster.posterID }
                        step("Записан и проверен постер «\(poster.displayName)» (\(poster.files.count) файлов).")
                    }
                    try ManagedPosterRegistry.save(registered)
                } catch {
                    for path in created { try? fm.removeItem(atPath: path) }
                    throw error
                }
            }
            result.installed = true
            result.posterOpened = refreshPosterBoard(clearCaches: true)
            step(result.posterOpened ? "PosterBoard открыт: выбери добавленные обои в галерее." : "Обои добавлены. Открой Настройки → Обои и выбери их в галерее.")
        } catch { result.errorMessage = error.localizedDescription; step(error.localizedDescription) }
        return result
    }

    /// Deletes only UUID descriptors recorded by this app after verified installation.
    static func deleteManagedPosters() throws -> Int {
        installLock.lock(); defer { installLock.unlock() }
        let records = try ManagedPosterRegistry.load()
        guard !records.isEmpty else { return 0 }
        let root = try findDescriptorsDirectory(onStep: { _ in })
        return try Hotd0gEngine.withAccess(path: root, createDir: false, requireWritable: true) { accessible in
            var remaining: [ManagedPosterRegistry.Record] = []
            var removed = 0
            var firstError: Error?
            for record in records {
                guard let uuid = UUID(uuidString: record.folder) else { throw MediaError.encoding }
                let target = (accessible as NSString).appendingPathComponent(uuid.uuidString.uppercased())
                do {
                    if FileManager.default.fileExists(atPath: target) { try FileManager.default.removeItem(atPath: target) }
                    removed += 1
                } catch { remaining.append(record); if firstError == nil { firstError = error } }
            }
            try ManagedPosterRegistry.save(remaining)
            _ = refreshPosterBoard(clearCaches: true)
            if let firstError { throw firstError }
            return removed
        }
    }

    // MARK: - Поиск хранилища

    /// Ищет каталог `descriptors` CollectionsPoster в контейнере PosterBoard.
    private static func findDescriptorsDirectory(onStep: (String) -> Void) throws -> String {
        var candidates: [String] = []

        if let exact = try? Hotd0gEngine.findContainer(exactBundleID: "com.apple.PosterBoard") {
            candidates.append(exact + "/" + storeRelativePath)
        }
        if let byName = try? Hotd0gEngine.findContainer(
            bundleIDKeywords: ["PosterBoard"],
            requiredRelativePath: storeRelativePath,
            allowRequiredPathWithoutMetadata: true
        ) {
            candidates.append(byName + "/" + storeRelativePath)
        }
        let standardVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion <= 16 ? "59" : "61"
        candidates.append(standaloneStorePath)
        for version in [standardVersion, "61", "60", "59"] {
            if let root = try? Hotd0gEngine.findContainer(exactBundleID: "com.apple.PosterBoard") {
                let direct = root + "/" + storeRelativePath + "/" + version + "/Extensions/" + extensionName + "/descriptors"
                candidates.append(direct)
            }
            candidates.append(standaloneStorePath + "/" + version + "/Extensions/" + extensionName + "/descriptors")
        }

        for candidate in candidates {
            // Доступ выдаём на конкретный путь: так список версий и Extensions читается
            // даже если общий grant на контейнер PosterBoard не сохраняется после findContainer.
            let found = try? Hotd0gEngine.withAccess(path: candidate, createDir: false, requireWritable: true) { accessible -> String? in
                if isDescriptorsDirectory(accessible) { return accessible }
                return descriptorsDirectory(inAccessibleStore: accessible)
            }
            if let found { return found }
        }

        // Резервный вариант: пройти по всем контейнерам приложений и найти нужный store.
        if let scanned = try? Hotd0gEngine.withAccess(path: applicationsRoot, requireWritable: false, body: { root -> String? in
            let fm = FileManager.default
            guard let names = try? fm.contentsOfDirectory(atPath: root) else { return nil }
            for name in names.sorted() {
                let store = (root as NSString).appendingPathComponent(name + "/" + storeRelativePath)
                if fm.fileExists(atPath: store), let found = descriptorsDirectory(inAccessibleStore: store) {
                    return found
                }
            }
            return nil
        }) {
            return scanned
        }

        throw NSError(domain: "PasscodeWallpaper", code: 404, userInfo: [
            NSLocalizedDescriptionKey: "Хранилище обоев PosterBoard не найдено. Открой Настройки → Обои один раз и повтори применение."
        ])
    }

    /// Путь уже указывает на `…/CollectionsPoster/descriptors`.
    private static func isDescriptorsDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        let fm = FileManager.default
        guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return false }
        return path.hasSuffix("/" + extensionName + "/descriptors")
    }

    /// В store лежат папки версий структуры (59/60/61…); берём самую новую с нужным расширением.
    private static func descriptorsDirectory(inAccessibleStore store: String) -> String? {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(atPath: store) else { return nil }
        let versions = children.filter { Int($0) != nil }.sorted { (Int($0) ?? 0) > (Int($1) ?? 0) }
        for version in versions {
            let extensionsRoot = store + "/" + version + "/Extensions"
            guard let extensions = try? fm.contentsOfDirectory(atPath: extensionsRoot) else { continue }
            guard let extensionFolder = extensions.first(where: { $0.caseInsensitiveCompare(extensionName) == .orderedSame }) else { continue }
            let descriptors = extensionsRoot + "/" + extensionFolder + "/descriptors"
            if fm.fileExists(atPath: descriptors) { return descriptors }
        }
        return nil
    }

    // MARK: - Сброс кэша PosterBoard

    /// Лучшая попытка: очистить кэш PosterBoard, чтобы SpringBoard перечитал список обоев,
    /// и открыть приложение PosterBoard. Если iOS не даёт доступ к кэшу — молча пропускаем.
    /// - Returns: `true`, если удалось попросить систему открыть PosterBoard.
    @discardableResult
    static func refreshPosterBoard(clearCaches: Bool) -> Bool {
        if clearCaches {
            let targets = [
                "/private/var/mobile/Library/Caches/com.apple.PosterBoard",
                "/private/var/mobile/Library/SpringBoard/PosterBoard"
            ]
            for target in targets {
                _ = try? Hotd0gEngine.withAccess(path: target, createDir: false, requireWritable: true) { accessible in
                    _ = hd_delete(accessible)
                }
            }
        }
        let opened = hd_open_posterboard()
        return (opened["ok"] as? NSNumber)?.boolValue ?? false
    }
}

private enum ManagedPosterRegistry {
    struct Record: Codable { let folder: String; let title: String }
    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TendiesManagedPosters.json")
    }
    static func load() throws -> [Record] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([Record].self, from: Data(contentsOf: url))
    }
    static func save(_ records: [Record]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: url, options: .atomic)
    }
}
