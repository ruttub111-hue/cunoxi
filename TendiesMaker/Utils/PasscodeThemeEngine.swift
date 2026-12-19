import Combine
import Foundation
import UIKit

/// Итог применения темы (клавиатура TelephonyUI + обои PosterBoard).
struct PasscodeThemeApplyResult {
    var written = 0
    var failed = 0
    var total = 0
    var keypadError: String?
    var firstError: String?
    var poster: PasscodeWallpaperInstallResult?
    var keypadAttempted = false
    var wallpaperRequested = true
}

/// Итог восстановления оригиналов.
struct PasscodeThemeRestoreResult {
    var restoredFiles = 0
    var deletedFiles = 0
    var removedPosters = 0
    var failedFiles = 0
    var failedPosters = 0
    var nothingToDo = false
    var firstError: String?
}

/// Движок темы экрана код-пароля: рендерит PNG клавиш, находит файлы в кэше
/// TelephonyUI, делает резервные копии и перезаписывает их через hotd0g-доступ;
/// устанавливает обои в PosterBoard и умеет откатывать изменения по манифесту.
///
/// Логика вынесена в `nonisolated static`-функции, чтобы её можно было запускать
/// на фоновой очереди и покрывать юнит-тестами без UI.
@MainActor
final class PasscodeThemeEngine: ObservableObject {
    @Published var isBusy = false
    @Published var progress = 0.0
    @Published var statusLine = ""
    @Published var logLines: [String] = []
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var backupFileCount = 0
    @Published var installedPosterCount = 0

    private let queue = DispatchQueue(label: "com.tendiesmaker.passcode-theme", qos: .userInitiated)
    private let maxLogLines = 120

    init() {
        refreshBackupStats()
    }

    // MARK: - Публичное API (главный поток)

    /// Применяет тему: PNG клавиш в TelephonyUI и (по желанию) обои в PosterBoard.
    /// - Parameter wallpaperSize: нативное разрешение экрана в пикселях (считается на главном потоке).
    func apply(photo: UIImage, settings rawSettings: PasscodePhotoSettings,
               wallpaperSize: CGSize, installWallpaper: Bool = false, keyImages: [String: Data]? = nil, languages: [String] = PasscodeTelephony.standardLanguages, boldSuffixes: [String] = PasscodeTelephony.boldSuffixes) {
        guard !isBusy else { return }
        let settings = rawSettings.normalized()
        isBusy = true
        progress = 0.0
        statusLine = ""
        logLines = []
        summary = nil
        errorMessage = nil

        let logger: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.appendLog(line) }
            }
        }
        let progressHandler: (Double) -> Void = { [weak self] value in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.progress = min(1, max(0, value)) }
            }
        }

        queue.async { [weak self] in
            let result = Self.runApply(
                photo: photo,
                settings: settings,
                wallpaperSize: wallpaperSize,
                installWallpaper: installWallpaper,
                keyImages: keyImages,
                languages: languages, boldSuffixes: boldSuffixes,
                onLog: logger,
                onProgress: progressHandler
            )
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishApply(result) }
            }
        }
    }

    /// Only explicitly supplied digits are written. No background or other keys are changed.
    func applyKeyImages(_ images: [String: Data], screenSize: CGSize, language: String = "ru", bold: Bool = true) {
        apply(photo: UIImage(), settings: .neutral, wallpaperSize: screenSize,
              installWallpaper: false, keyImages: images, languages: [StudioThemeArchive.normalizedLanguage(language)], boldSuffixes: bold ? ["", "-bold"] : [""])
    }

    nonisolated static func loadCurrentKeyImages(language: String) throws -> [String: UIImage] {
        if let error = prepareBestEffort(onLog: { _ in }) { throw error }
        let discovery = try discoverKeypadTargets(languages: [StudioThemeArchive.normalizedLanguage(language)], boldSuffixes: ["", "-bold"], onLog: { _ in })
        var result: [String: UIImage] = [:]
        for item in discovery.items where result[item.key] == nil {
            let image = try? Hotd0gEngine.withAccess(path: item.path, createDir: false, requireWritable: false) { path -> UIImage? in
                guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                      ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 4 * 1024 * 1024,
                      let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
                return UIImage(data: data)
            }
            if let image { result[item.key] = image }
        }
        guard !result.isEmpty else { throw NSError(domain: "Passcode", code: 404, userInfo: [NSLocalizedDescriptionKey: "Изображения в TelephonyUI не найдены. Открой системную клавиатуру код-пароля и повтори."]) }
        return result
    }

    /// Восстанавливает оригинальные PNG из резервных копий и удаляет созданные нами файлы
    /// и установленные обои (по манифесту).
    func restore() {
        guard !isBusy else { return }
        isBusy = true
        progress = 0.0
        statusLine = ""
        logLines = []
        summary = nil
        errorMessage = nil

        let logger: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.appendLog(line) }
            }
        }
        let progressHandler: (Double) -> Void = { [weak self] value in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.progress = min(1, max(0, value)) }
            }
        }

        queue.async { [weak self] in
            let result = Self.runRestore(onLog: logger, onProgress: progressHandler)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishRestore(result) }
            }
        }
    }

    func refreshBackupStats() {
        let manifest = Self.loadManifest()
        backupFileCount = manifest.files.count
        installedPosterCount = manifest.installedPosters.count
    }

    func clearLog() {
        guard !isBusy else { return }
        logLines = []
        statusLine = ""
    }

    // MARK: - Завершение на главном потоке

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > maxLogLines {
            logLines.removeFirst(logLines.count - maxLogLines)
        }
        statusLine = line
    }

    private func finishApply(_ result: PasscodeThemeApplyResult) {
        isBusy = false
        progress = 1.0
        refreshBackupStats()

        var parts: [String] = []
        if result.written > 0 && result.failed == 0 {
            parts.append("Клавиатура: заменено \(result.written) PNG")
        } else if result.written > 0 {
            parts.append("Клавиатура: заменено \(result.written) из \(result.total), ошибок \(result.failed)")
        } else if result.keypadAttempted {
            parts.append("Клавиатура: файлы не изменены")
        }

        if let poster = result.poster {
            if poster.installed {
                parts.append(poster.posterOpened
                             ? "обои добавлены в PosterBoard, приложение открыто"
                             : "обои добавлены в PosterBoard — открой Настройки → Обои и выбери «Tendies Maker»")
            } else {
                parts.append("обои не установлены")
            }
        }
        summary = parts.isEmpty ? "Готово" : parts.joined(separator: " · ")

        if let firstError = result.firstError, !firstError.isEmpty {
            errorMessage = firstError
        } else {
            errorMessage = nil
        }

        let summaryLine: String
        if let poster = result.poster, poster.installed {
            summaryLine = "Готово: клавиатура \(result.written)/\(result.total) PNG, обои добавлены (id \(poster.posterID.map(String.init) ?? "?"))."
        } else {
            summaryLine = "Готово: клавиатура \(result.written)/\(result.total) PNG."
        }
        appendLog(summaryLine)
    }

    private func finishRestore(_ result: PasscodeThemeRestoreResult) {
        isBusy = false
        progress = 1.0
        refreshBackupStats()

        if result.nothingToDo {
            summary = "Резервных копий нет — восстанавливать нечего"
            errorMessage = nil
            return
        }

        var parts: [String] = []
        if result.restoredFiles > 0 { parts.append("возвращено файлов: \(result.restoredFiles)") }
        if result.deletedFiles > 0 { parts.append("удалено созданных файлов: \(result.deletedFiles)") }
        if result.removedPosters > 0 { parts.append("удалено обоев: \(result.removedPosters)") }
        if result.failedFiles > 0 { parts.append("ошибок файлов: \(result.failedFiles)") }
        if result.failedPosters > 0 { parts.append("ошибок обоев: \(result.failedPosters)") }
        summary = parts.isEmpty ? "Восстановление завершено" : parts.joined(separator: " · ")
        errorMessage = result.firstError
        let leftFiles = result.failedFiles + result.failedPosters
        appendLog(leftFiles == 0
                  ? "Восстановление завершено: оригиналы возвращены."
                  : "Восстановление завершено с ошибками: \(leftFiles) записей осталось в манифесте.")
    }

    // MARK: - Хранилище манифеста и резервных копий

    nonisolated static var storageDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent("TendiesMaker", isDirectory: true)
    }

    nonisolated static var backupDirectory: URL {
        storageDirectory.appendingPathComponent("Originals", isDirectory: true)
    }

    nonisolated static var manifestURL: URL {
        storageDirectory.appendingPathComponent("passcode-theme-manifest.json")
    }

    /// Имя файла резервной копии: путь с заменой `/` на `_`.
    nonisolated static func backupFileName(for targetPath: String) -> String {
        targetPath.replacingOccurrences(of: "/", with: "_")
    }

    nonisolated static func loadManifest(from url: URL = PasscodeThemeEngine.manifestURL) -> PasscodeThemeManifest {
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(PasscodeThemeManifest.self, from: data) else {
            return PasscodeThemeManifest()
        }
        return manifest
    }

    nonisolated static func saveManifest(_ manifest: PasscodeThemeManifest, to url: URL = PasscodeThemeEngine.manifestURL) throws {
        let fm = FileManager.default
        if manifest.files.isEmpty && manifest.installedPosters.isEmpty {
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
            return
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    // MARK: - Поиск и разбор файлов TelephonyUI (тестируемые helpers)

    /// Существующие каталоги TelephonyUI в кэше: сначала стандартные 10, 9, 8,
    /// затем любые другие `TelephonyUI*`. Возвращает полные пути.
    nonisolated static func existingTelephonyDirectories(cachesRoot: String = PasscodeTelephony.cachesRoot,
                                                         fileManager: FileManager = .default) -> [String] {
        let base = cachesRoot.hasSuffix("/") ? String(cachesRoot.dropLast()) : cachesRoot
        var names = PasscodeTelephony.directoryNames
        if let entries = try? fileManager.contentsOfDirectory(atPath: base) {
            for entry in entries.sorted() where entry.lowercased().hasPrefix("telephonyui") {
                if !names.contains(where: { $0.caseInsensitiveCompare(entry) == .orderedSame }) {
                    names.append(entry)
                }
            }
        }
        var result: [String] = []
        for name in names {
            let full = base + "/" + name
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue {
                result.append(full)
            }
        }
        return result
    }

    /// Имена файлов (не пути), подходящие цифре: существующие совпадения по шаблонам
    /// swiss-knife + стандартные имена для русского и английского языков.
    nonisolated static func collectRelativeTargetNames(in baseDir: String, languages: [String],
                                                       boldSuffixes: [String],
                                                       fileManager: FileManager = .default) -> [String: [String]] {
        var targets: [String: [String]] = [:]
        var seen: [String: Set<String>] = [:]

        func append(_ name: String, for key: String) {
            if seen[key, default: []].insert(name).inserted {
                targets[key, default: []].append(name)
            }
        }

        if let enumerator = fileManager.enumerator(atPath: baseDir) {
            for case let file as String in enumerator {
                let lower = file.lowercased()
                guard lower.hasSuffix(".png"), !file.hasPrefix(".") else { continue }
                for digit in 0...9 where
                    lower.contains("other-2-\(digit)--dark") ||
                    lower.contains("-\(digit)-") ||
                    lower.contains("_\(digit)_") ||
                    lower.contains("_\(digit)@") {
                    append(file, for: "\(digit)")
                }
            }
        }

        for key in PasscodeKeypadLayout.keyOrder {
            for name in PasscodeTelephony.standardFileNames(key: key, languages: languages, boldSuffixes: boldSuffixes) {
                append(name, for: key)
            }
        }
        return targets
    }

    /// Полный список целей: для каждого каталога — все файлы по цифрам в порядке 1…9, 0.
    nonisolated static func targetPaths(inDirectories directories: [String], languages: [String],
                                        boldSuffixes: [String],
                                        fileManager: FileManager = .default) -> [(key: String, path: String)] {
        var result: [(key: String, path: String)] = []
        var seenPaths = Set<String>()
        for dir in directories {
            let base = dir.hasSuffix("/") ? String(dir.dropLast()) : dir
            let targets = collectRelativeTargetNames(in: base, languages: languages,
                                                     boldSuffixes: boldSuffixes, fileManager: fileManager)
            for key in PasscodeKeypadLayout.keyOrder {
                for name in targets[key] ?? [] {
                    let path = base + "/" + name
                    // Один и тот же PNG может подойти под шаблоны двух цифр (например,
                    // other-2-5--dark.png содержит и «-2-», и «other-2-5--dark»). Рисунок
                    // кружка у всех клавиш один, поэтому путь включаем в работу один раз.
                    if seenPaths.insert(path).inserted {
                        result.append((key: key, path: path))
                    }
                }
            }
        }
        return result
    }

    // MARK: - Применение

    private struct KeypadTarget {
        let key: String
        let path: String
    }

    /// Готовит hotd0g. Отказ именно по `Library/Caches` (iOS 27.2+ закрывает общий
    /// grant на кэш) не фатален: вызывающий код попробует каталоги TelephonyUI и
    /// хранилище PosterBoard по отдельности. Фатальные ошибки (нет соединения и т.п.)
    /// возвращаются вызывающему.
    private nonisolated static func prepareBestEffort(onLog: (String) -> Void) -> Error? {
        do {
            try Hotd0gEngine.prepare()
            return nil
        } catch let error as Hotd0gOperationError {
            switch error {
            case .notReadable, .notWritable, .grantFailed:
                onLog("hotd0g: доступ к Library/Caches не подтверждён (\(error.localizedDescription)) — пробую нужные пути по отдельности.")
                return nil
            default:
                return error
            }
        } catch {
            return error
        }
    }

    /// Основной сценарий применения на фоновой очереди.
    nonisolated static func runApply(photo: UIImage, settings: PasscodePhotoSettings,
                                     wallpaperSize: CGSize, installWallpaper: Bool,
                                     keyImages: [String: Data]? = nil,
                                     languages: [String] = PasscodeTelephony.standardLanguages,
                                     boldSuffixes: [String] = PasscodeTelephony.boldSuffixes,
                                     onLog: (String) -> Void, onProgress: (Double) -> Void) -> PasscodeThemeApplyResult {
        var result = PasscodeThemeApplyResult()
        result.wallpaperRequested = installWallpaper
        let settings = settings.normalized()

        onProgress(0.02)
        onLog("hotd0g: подготовка доступа…")
        if let prepareError = prepareBestEffort(onLog: onLog) {
            let message = prepareError.localizedDescription
            result.firstError = message
            result.keypadError = message
            onLog("hotd0g: \(message)")
            return result
        }

        let canvas = PasscodePhotoRenderer.keypadCanvasSize(forScreen: wallpaperSize)
        let maxDimension = max(wallpaperSize.width, wallpaperSize.height) * 1.6
        var lockPNG = Data()
        let keyPNGs: [String: Data]
        if let keyImages {
            keyPNGs = keyImages.filter { PasscodeKeypadLayout.keyOrder.contains($0.key) && !$0.value.isEmpty }
        } else {
            guard let adjusted = PasscodePhotoRenderer.adjusted(photo, settings: settings, maxDimension: maxDimension) else {
                let message = "Не удалось обработать фото. Попробуй другое изображение."
                result.firstError = message
                result.keypadError = message
                onLog(message)
                return result
            }
            if installWallpaper {
                guard let wallpaper = PasscodePhotoRenderer.wallpaper(base: adjusted, settings: settings, targetSize: wallpaperSize),
                      let png = wallpaper.pngData(), !png.isEmpty else {
                    let message = "Не удалось отрисовать обои в разрешении экрана."
                    result.firstError = message
                    result.keypadError = message
                    onLog(message)
                    return result
                }
                lockPNG = png
            }
            keyPNGs = PasscodeKeypadRenderer.renderKeyPNGs(base: adjusted, settings: settings, canvas: canvas)
        }
        guard !keyPNGs.isEmpty else {
            result.firstError = "Выбери фото хотя бы для одной клавиши."
            result.keypadError = result.firstError
            return result
        }
        onLog("Подготовлено изображений клавиш: \(keyPNGs.count). Меняются только выбранные цифры.")
        onProgress(0.12)

        // 2. Клавиатура TelephonyUI.
        result.keypadAttempted = true
        do {
            let discovery = try discoverKeypadTargets(languages: languages,
                                                      boldSuffixes: boldSuffixes,
                                                      onLog: onLog)
            let items = discovery.items.filter { keyPNGs[$0.key] != nil }
            result.total = items.count
            onLog("TelephonyUI: найдено каталогов \(discovery.directories.count), целей \(items.count)")
            if items.isEmpty {
                throw NSError(domain: "PasscodeTheme", code: 426, userInfo: [
                    NSLocalizedDescriptionKey: "В TelephonyUI не найдено файлов для замены. Открой системный экран ввода кода один раз и повтори."
                ])
            }

            var manifest = loadManifest()
            let backupDir = backupDirectory

            // Для каждой цели: резервная копия (если ещё не сделана), перезапись и проверка чтением.
            for (index, item) in items.enumerated() {
                guard let data = keyPNGs[item.key] else { continue }
                do {
                    try Hotd0gEngine.withAccess(path: item.path, createDir: true, requireWritable: true) { accessible in
                        try backupIfNeeded(targetPath: item.path, accessPath: accessible, backupDirectory: backupDir,
                                           manifest: &manifest)
                        try replaceFile(data: data, at: accessible)
                        guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: accessible)),
                              readBack == data else {
                            throw NSError(domain: "PasscodeTheme", code: 427, userInfo: [
                                NSLocalizedDescriptionKey: "Файл не прошёл проверку чтением после записи."
                            ])
                        }
                    }
                    result.written += 1
                } catch {
                    result.failed += 1
                    let message = error.localizedDescription
                    if result.firstError == nil { result.firstError = message }
                    if result.keypadError == nil { result.keypadError = message }
                    onLog("Не удалось записать \(shortName(item.path)): \(message)")
                }
                let done = index + 1
                onProgress(0.12 + 0.58 * Double(done) / Double(max(1, items.count)))
                if done % 10 == 0 || done == items.count {
                    onLog("Клавиатура: \(done)/\(items.count) (успешно \(result.written), ошибок \(result.failed))")
                }
            }
        } catch {
            let message = error.localizedDescription
            result.keypadError = message
            if result.firstError == nil { result.firstError = message }
            onLog("Клавиатура: \(message)")
        }

        // 3. Обои PosterBoard.
        if installWallpaper {
            onProgress(0.74)
            onLog("PosterBoard: ищу хранилище обоев…")
            let posterResult = PasscodeWallpaperInstaller.install(lockPNG: lockPNG, pixelSize: wallpaperSize,
                                                                  name: "Tendies Maker", onStep: onLog)
            result.poster = posterResult
            if posterResult.installed, let descriptorPath = posterResult.descriptorPath {
                var manifest = loadManifest()
                if !manifest.installedPosters.contains(descriptorPath) {
                    manifest.installedPosters.append(descriptorPath)
                    do {
                        try saveManifest(manifest)
                    } catch {
                        onLog("Не удалось сохранить манифест обоев: \(error.localizedDescription)")
                    }
                }
            } else if let error = posterResult.errorMessage {
                if result.firstError == nil { result.firstError = error }
                onLog("Обои: \(error)")
            }
            onProgress(0.98)
        } else {
            onProgress(0.98)
        }

        return result
    }

    /// Находит цели в кэше TelephonyUI. Сначала пробует общий доступ к `Library/Caches`,
    /// затем — доступ к каждому каталогу TelephonyUI по отдельности (на случай, если
    /// iOS 27.2+ отклоняет grant на сам Caches).
    private nonisolated static func discoverKeypadTargets(languages: [String], boldSuffixes: [String],
                                                          onLog: (String) -> Void) throws
        -> (directories: [String], items: [KeypadTarget]) {
        let cachesRoot = PasscodeTelephony.cachesRoot
        var rootError: Error?

        do {
            let found = try Hotd0gEngine.withAccess(path: cachesRoot, createDir: false, requireWritable: true) { accessibleRoot -> (directories: [String], items: [KeypadTarget]) in
                let dirs = existingTelephonyDirectories(cachesRoot: accessibleRoot)
                let items = targetPaths(inDirectories: dirs, languages: languages, boldSuffixes: boldSuffixes)
                    .map { KeypadTarget(key: $0.key, path: $0.path) }
                return (dirs, items)
            }
            if !found.items.isEmpty {
                return found
            }
            if !found.directories.isEmpty {
                onLog("TelephonyUI: каталоги есть (\(found.directories.count)), но целей не найдено — проверяю по одному…")
            }
        } catch {
            rootError = error
            onLog("hotd0g: общий доступ к Library/Caches не выдан (\(error.localizedDescription)) — пробую каталоги TelephonyUI по отдельности")
        }

        var dirs: [String] = []
        var items: [KeypadTarget] = []
        for name in PasscodeTelephony.directoryNames {
            let dirPath = cachesRoot + "/" + name
            do {
                let found = try Hotd0gEngine.withAccess(path: dirPath, createDir: false, requireWritable: true) { accessible -> (String, [KeypadTarget])? in
                    var isDir: ObjCBool = false
                    guard FileManager.default.fileExists(atPath: accessible, isDirectory: &isDir), isDir.boolValue else {
                        return nil
                    }
                    let targets = targetPaths(inDirectories: [accessible], languages: languages,
                                              boldSuffixes: boldSuffixes)
                        .map { KeypadTarget(key: $0.key, path: $0.path) }
                    return (accessible, targets)
                }
                if let found {
                    dirs.append(found.0)
                    items.append(contentsOf: found.1)
                }
            } catch {
                // Каталога нет или доступ к нему не выдан — пробуем следующий.
                continue
            }
        }

        if dirs.isEmpty {
            if let rootError { throw rootError }
            throw NSError(domain: "PasscodeTheme", code: 414, userInfo: [
                NSLocalizedDescriptionKey: "Кэш TelephonyUI не найден. Открой системный экран ввода кода-пароля один раз (чтобы iOS создала кэш) и повтори применение."
            ])
        }
        return (dirs, items)
    }

    // MARK: - Запись и бэкапы (вызывается внутри withAccess)

    nonisolated static func backupIfNeeded(targetPath: String, accessPath: String, backupDirectory: URL,
                                           manifest: inout PasscodeThemeManifest) throws {
        if manifest.files.contains(where: { $0.targetPath == targetPath }) { return }
        let fm = FileManager.default
        if fm.fileExists(atPath: accessPath) {
            try fm.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            let name = backupFileName(for: targetPath)
            let backupURL = backupDirectory.appendingPathComponent(name)
            let sourceData = try Data(contentsOf: URL(fileURLWithPath: accessPath))
            if fm.fileExists(atPath: backupURL.path) {
                try? fm.removeItem(at: backupURL)
            }
            try sourceData.write(to: backupURL, options: .atomic)
            manifest.files.append(PasscodeBackupRecord(targetPath: targetPath, backupFileName: name))
        } else {
            // Файла до нас не было — при восстановлении его нужно удалить.
            manifest.files.append(PasscodeBackupRecord(targetPath: targetPath, backupFileName: nil))
        }
        try saveManifest(manifest)
    }

    /// Перезапись файла: существующий файл — через truncate+write, новый — атомарно.
    nonisolated static func replaceFile(data: Data, at path: String) throws {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        if !fm.fileExists(atPath: path) {
            let parent = url.deletingLastPathComponent()
            if !fm.fileExists(atPath: parent.path) {
                try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            }
            try data.write(to: url, options: .atomic)
            return
        }
        let handle = try FileHandle(forWritingTo: url)
        do {
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            try? handle.close()
            throw error
        }
    }

    // MARK: - Восстановление

    nonisolated static func runRestore(onLog: (String) -> Void,
                                       onProgress: (Double) -> Void) -> PasscodeThemeRestoreResult {
        var result = PasscodeThemeRestoreResult()
        var manifest = loadManifest()
        guard !manifest.files.isEmpty || !manifest.installedPosters.isEmpty else {
            result.nothingToDo = true
            onProgress(1.0)
            onLog("Резервных копий нет — восстанавливать нечего.")
            return result
        }

        onProgress(0.02)
        onLog("Восстановление: подготовка hotd0g…")
        if let prepareError = prepareBestEffort(onLog: onLog) {
            let message = prepareError.localizedDescription
            result.firstError = message
            onLog("hotd0g: \(message)")
            return result
        }

        let fm = FileManager.default
        let backupDir = backupDirectory
        let records = manifest.files
        var remainingRecords: [PasscodeBackupRecord] = []

        for (index, record) in records.enumerated() {
            do {
                if let backupName = record.backupFileName {
                    let backupURL = backupDir.appendingPathComponent(backupName)
                    guard fm.fileExists(atPath: backupURL.path) else {
                        throw NSError(domain: "PasscodeTheme", code: 404, userInfo: [
                            NSLocalizedDescriptionKey: "Резервная копия не найдена — файл не тронут."
                        ])
                    }
                    let original = try Data(contentsOf: backupURL)
                    try Hotd0gEngine.withAccess(path: record.targetPath, createDir: true, requireWritable: true) { accessible in
                        try replaceFile(data: original, at: accessible)
                        guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: accessible)),
                              readBack == original else {
                            throw NSError(domain: "PasscodeTheme", code: 427, userInfo: [
                                NSLocalizedDescriptionKey: "Файл не прошёл проверку чтением после восстановления."
                            ])
                        }
                    }
                    try? fm.removeItem(at: backupURL)
                    result.restoredFiles += 1
                } else {
                    // Файл был создан нами — удаляем. Доступ берём на родительский каталог:
                    // для unlink нужны права на каталог, а не только на сам файл. Если файла
                    // уже нет (кэш очищен системой), запись просто убираем из манифеста.
                    let target = record.targetPath
                    if fm.fileExists(atPath: target) {
                        let parent = (target as NSString).deletingLastPathComponent
                        let name = (target as NSString).lastPathComponent
                        try Hotd0gEngine.withAccess(path: parent, createDir: false, requireWritable: true) { accessibleParent in
                            let filePath = (accessibleParent as NSString).appendingPathComponent(name)
                            let res = hd_delete(filePath)
                            let ok = (res["ok"] as? NSNumber)?.boolValue ?? false
                            if !ok {
                                throw NSError(domain: "PasscodeTheme", code: Int((res["errnoValue"] as? NSNumber)?.intValue ?? 0), userInfo: [
                                    NSLocalizedDescriptionKey: "Не удалось удалить созданный файл (errno \((res["errnoValue"] as? NSNumber)?.intValue ?? 0))."
                                ])
                            }
                        }
                    }
                    result.deletedFiles += 1
                }
            } catch {
                result.failedFiles += 1
                remainingRecords.append(record)
                if result.firstError == nil { result.firstError = error.localizedDescription }
                onLog("Не удалось восстановить \(shortName(record.targetPath)): \(error.localizedDescription)")
            }
            onProgress(0.05 + 0.55 * Double(index + 1) / Double(max(1, records.count)))
        }

        // Установленные нами обои удаляем из descriptors.
        let posters = manifest.installedPosters
        var remainingPosters: [String] = []
        for (index, folder) in posters.enumerated() {
            do {
                try Hotd0gEngine.withAccess(path: folder, createDir: false, requireWritable: true) { accessible in
                    let res = hd_delete(accessible)
                    let ok = (res["ok"] as? NSNumber)?.boolValue ?? false
                    if !ok {
                        throw NSError(domain: "PasscodeTheme", code: Int((res["errnoValue"] as? NSNumber)?.intValue ?? 0), userInfo: [
                            NSLocalizedDescriptionKey: "Не удалось удалить каталог обоев (errno \((res["errnoValue"] as? NSNumber)?.intValue ?? 0))."
                        ])
                    }
                }
                result.removedPosters += 1
            } catch {
                result.failedPosters += 1
                remainingPosters.append(folder)
                if result.firstError == nil { result.firstError = error.localizedDescription }
                onLog("Не удалось удалить обои \(shortName(folder)): \(error.localizedDescription)")
            }
            onProgress(0.62 + 0.30 * Double(index + 1) / Double(max(1, posters.count)))
        }

        manifest.files = remainingRecords
        manifest.installedPosters = remainingPosters
        do {
            try saveManifest(manifest)
        } catch {
            onLog("Не удалось обновить манифест: \(error.localizedDescription)")
        }
        if remainingRecords.isEmpty && remainingPosters.isEmpty {
            try? fm.removeItem(at: backupDir)
        }
        if result.removedPosters > 0 {
            onProgress(0.94)
            if PasscodeWallpaperInstaller.refreshPosterBoard(clearCaches: true) {
                onLog("PosterBoard открыт для обновления списка обоев.")
            }
        }
        onProgress(1.0)
        return result
    }

    // MARK: - Вспомогательное

    /// Короткое имя файла для лога (без длинного пути).
    nonisolated static func shortName(_ path: String) -> String {
        let parts = path.split(separator: "/")
        guard parts.count >= 2 else { return path }
        return String(parts[parts.count - 2]) + "/" + String(parts[parts.count - 1])
    }
}
