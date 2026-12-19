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
        result.posterID = poster.posterID

        do {
            let descriptorsDirectory = try findDescriptorsDirectory(onStep: step)
            step("PosterBoard: хранилище обоев найдено")

            try Hotd0gEngine.withAccess(path: descriptorsDirectory, createDir: false, requireWritable: true) { accessibleDescriptors in
                let fileManager = FileManager.default
                let target = (accessibleDescriptors as NSString).appendingPathComponent(poster.folderName)
                // На всякий случай убираем старый каталог с тем же UUID (не должно случаться).
                if fileManager.fileExists(atPath: target) {
                    try? fileManager.removeItem(atPath: target)
                }
                for file in poster.files {
                    let fullPath = (target as NSString).appendingPathComponent(file.path)
                    let parent = (fullPath as NSString).deletingLastPathComponent
                    try fileManager.createDirectory(atPath: parent, withIntermediateDirectories: true, attributes: nil)
                    try file.data.write(to: URL(fileURLWithPath: fullPath), options: .atomic)
                }
                // Проверяем, что каждый файл действительно лёг на диск и читается обратно.
                for file in poster.files {
                    let fullPath = (target as NSString).appendingPathComponent(file.path)
                    guard let written = try? Data(contentsOf: URL(fileURLWithPath: fullPath)), written == file.data else {
                        throw NSError(domain: "PasscodeWallpaper", code: 1, userInfo: [
                            NSLocalizedDescriptionKey: "Файл обоев не записался: \(file.path)"
                        ])
                    }
                }
                result.descriptorPath = target
            }
            result.installed = true
            step("PosterBoard: обои записаны и проверены (\(poster.files.count) файлов, id \(poster.posterID))")

            // Не критично: чистим кэш PosterBoard, чтобы новые обои появились в галерее,
            // и пробуем открыть PosterBoard.
            let posterOpened = refreshPosterBoard(clearCaches: true)
            result.posterOpened = posterOpened
            step(posterOpened
                 ? "PosterBoard открыт — выбери новые обои «\(poster.displayName)» в галерее"
                 : "PosterBoard не открылся автоматически — открой Настройки → Обои и выбери «\(poster.displayName)»")
        } catch {
            result.errorMessage = error.localizedDescription
            step("PosterBoard: \(error.localizedDescription)")
        }
        return result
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
