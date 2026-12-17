import Foundation
import Combine
import UIKit
import Photos

struct PosterInstallResult {
    let installed: Bool
    let posterOpened: Bool
    let steps: [String]
}

/// Thin Swift helpers over the hotd0g shim (GPL-3.0, github.com/lostfnm/hotd0g).
enum Hotd0gBridge {
    static func flag(_ dict: [AnyHashable: Any], _ key: String) -> Bool {
        if let number = dict[AnyHashable(key)] as? NSNumber { return number.boolValue }
        return dict[AnyHashable(key)] as? Bool ?? false
    }

    static func text(_ dict: [AnyHashable: Any], _ key: String) -> String {
        if let value = dict[AnyHashable(key)] as? String { return value }
        if let number = dict[AnyHashable(key)] as? NSNumber { return number.stringValue }
        return ""
    }

    static func entries(_ list: [AnyHashable: Any]) -> [[AnyHashable: Any]] {
        guard let raw = list[AnyHashable("entries")] as? [Any] else { return [] }
        return raw.compactMap { $0 as? [AnyHashable: Any] }
    }

    static func exists(_ path: String) -> Bool {
        flag(hd_status(path), "exists")
    }

    static func detail(_ dict: [AnyHashable: Any]) -> String {
        let error = text(dict, "error")
        if !error.isEmpty { return error }
        let detail = text(dict, "detail")
        if !detail.isEmpty { return detail }
        let errnoValue = text(dict, "errnoValue")
        return errnoValue.isEmpty ? "неизвестная ошибка" : "errno \(errnoValue)"
    }
}

/// Installs a rendered wallpaper into PosterBoard through the hotd0g sandbox escape.
/// Runs blocking XPC calls, so call it from a background queue.
enum PasscodeWallpaperInstaller {
    private static let posterExtension = "com.apple.WallpaperKit.CollectionsPoster"
    private static let appRoot = "/private/var/mobile/Containers/Data/Application"
    private static let groupRoot = "/private/var/mobile/Containers/Shared/AppGroup"
    private static let libraryRoot = "/private/var/mobile/Library"
    private static let storeFolder = "PRBPosterExtensionDataStore"

    private enum Route { case photos, fid }

    static func install(jpegData: Data, pixelSize: CGSize,
                        onStep: @escaping (String) -> Void) -> PosterInstallResult {
        var steps: [String] = []
        func step(_ line: String) {
            steps.append(line)
            onStep(line)
        }
        func finish(installed: Bool = false, opened: Bool = false) -> PosterInstallResult {
            PosterInstallResult(installed: installed, posterOpened: opened, steps: steps)
        }

        let conn = hd_connect()
        guard Hotd0gBridge.flag(conn, "ok") else {
            step("hotd0g: нет подключения к VoiceShortcuts.xpc — \(Hotd0gBridge.detail(conn))")
            return finish()
        }
        step("hotd0g: подключение к VoiceShortcuts.xpc установлено")

        var descriptors: String?
        var route: Route = .photos

        let rootGrant = hd_photos_grant(appRoot)
        if Hotd0gBridge.flag(rootGrant, "ok") {
            step("hotd0g: доступ к контейнерам приложений получен")
            descriptors = findDescriptors(root: appRoot, children: Hotd0gBridge.entries(hd_list(appRoot)))
        } else {
            step("hotd0g: контейнеры приложений недоступны — \(Hotd0gBridge.detail(rootGrant))")
        }

        if descriptors == nil {
            let groupGrant = hd_photos_grant(groupRoot)
            if Hotd0gBridge.flag(groupGrant, "ok") {
                step("hotd0g: доступ к общим контейнерам приложений получен")
                descriptors = findDescriptors(root: groupRoot, children: Hotd0gBridge.entries(hd_list(groupRoot)))
            } else {
                step("hotd0g: общие контейнеры недоступны — \(Hotd0gBridge.detail(groupGrant))")
            }
        }

        if descriptors == nil {
            let libraryGrant = hd_fid_grant(libraryRoot)
            if Hotd0gBridge.flag(libraryGrant, "ok") {
                step("hotd0g: доступ к Library получен")
                let store = libraryRoot + "/Application Support/" + storeFolder
                if Hotd0gBridge.exists(store), let found = descriptorsPath(inStore: store) {
                    descriptors = found
                    route = .fid
                }
            } else {
                step("hotd0g: Library недоступна — \(Hotd0gBridge.detail(libraryGrant))")
            }
        }

        guard let descriptorsPath = descriptors else {
            step("PosterBoard: хранилище \(storeFolder) не найдено")
            return finish()
        }
        step("PosterBoard: хранилище обоев найдено")

        // The descriptor directory must be writable. A fresh traversal grant on the exact
        // directory is preferred; if the provider refuses the deeper path, an already
        // writable directory (covered by the earlier root grant) is good enough.
        let writeGrant = route == .photos ? hd_photos_grant(descriptorsPath) : hd_fid_grant(descriptorsPath)
        let writableNow = Hotd0gBridge.flag(hd_status(descriptorsPath), "writable")
        if Hotd0gBridge.flag(writeGrant, "ok") {
            step("hotd0g: доступ на запись к каталогу обоев получен")
        } else if writableNow {
            step("hotd0g: каталог обоев уже доступен на запись")
        } else {
            step("hotd0g: нет доступа на запись к каталогу обоев — \(Hotd0gBridge.detail(writeGrant))")
            return finish()
        }

        guard let poster = PasscodePosterBuilder.make(jpegData: jpegData, pixelSize: pixelSize) else {
            step("Не удалось собрать пакет обоев для PosterBoard")
            return finish()
        }
        let remoteDir = descriptorsPath + "/" + poster.folderName
        let madeRoot = hd_mkdir(remoteDir)
        guard Hotd0gBridge.flag(madeRoot, "ok") else {
            step("Не удалось создать каталог обоев в PosterBoard — \(Hotd0gBridge.detail(madeRoot))")
            return finish()
        }

        var written = 0
        for file in poster.files {
            let fullPath = remoteDir + "/" + file.path
            let parent = (fullPath as NSString).deletingLastPathComponent
            let madeParent = hd_mkdir(parent)
            guard Hotd0gBridge.flag(madeParent, "ok") else {
                step("Не удалось создать каталог \(parent) — \(Hotd0gBridge.detail(madeParent))")
                cleanup(remoteDir)
                return finish()
            }
            let wrote = hd_write(fullPath, file.data)
            guard Hotd0gBridge.flag(wrote, "ok") else {
                step("Ошибка записи \(file.path) — \(Hotd0gBridge.detail(wrote))")
                cleanup(remoteDir)
                return finish()
            }
            written += 1
        }

        // Read back every file through the same primitive to make sure nothing was
        // silently dropped (the write path is the part hotd0g's PoC never exercises).
        var verified = 0
        for file in poster.files {
            let fullPath = remoteDir + "/" + file.path
            let status = hd_status(fullPath)
            if Hotd0gBridge.flag(status, "exists") && Hotd0gBridge.text(status, "size") == String(file.data.count) {
                verified += 1
            }
        }
        guard verified == poster.files.count else {
            step("PosterBoard: после записи подтвердилось только \(verified) из \(poster.files.count) файлов")
            cleanup(remoteDir)
            return finish()
        }
        step("PosterBoard: обои записаны и проверены (\(written) файлов, id \(poster.posterID))")

        let opened = hd_open_posterboard()
        let posterOpened = Hotd0gBridge.flag(opened, "ok")
        step(posterOpened
             ? "PosterBoard открыт — выбери новые обои в галерее"
             : "PosterBoard не открылся автоматически — открой Настройки → Обои")
        return finish(installed: true, opened: posterOpened)
    }

    private static func cleanup(_ remoteDir: String) {
        _ = hd_delete(remoteDir)
    }

    private static func findDescriptors(root: String, children: [[AnyHashable: Any]]) -> String? {
        for entry in children {
            let name = Hotd0gBridge.text(entry, "name")
            guard !name.isEmpty else { continue }
            let isDir = Hotd0gBridge.flag(entry, "isDir") || Hotd0gBridge.flag(entry, "linkIsDir")
            guard isDir else { continue }
            let store = root + "/" + name + "/Library/Application Support/" + storeFolder
            if Hotd0gBridge.exists(store), let found = descriptorsPath(inStore: store) {
                return found
            }
        }
        // If the root grant is not inherited by children on this iOS build, grant the
        // individual container before probing it.
        for entry in children {
            let name = Hotd0gBridge.text(entry, "name")
            guard !name.isEmpty else { continue }
            let isDir = Hotd0gBridge.flag(entry, "isDir") || Hotd0gBridge.flag(entry, "linkIsDir")
            guard isDir else { continue }
            let container = root + "/" + name
            let grant = hd_photos_grant(container)
            guard Hotd0gBridge.flag(grant, "ok") else { continue }
            let store = container + "/Library/Application Support/" + storeFolder
            if Hotd0gBridge.exists(store), let found = descriptorsPath(inStore: store) {
                return found
            }
        }
        return nil
    }

    private static func descriptorsPath(inStore store: String) -> String? {
        let versions = Hotd0gBridge.entries(hd_list(store))
            .filter { Hotd0gBridge.flag($0, "isDir") && Int(Hotd0gBridge.text($0, "name")) != nil }
            .sorted { (Int(Hotd0gBridge.text($0, "name")) ?? 0) > (Int(Hotd0gBridge.text($1, "name")) ?? 0) }
        for version in versions {
            let path = store + "/" + Hotd0gBridge.text(version, "name")
                + "/Extensions/" + posterExtension + "/descriptors"
            if Hotd0gBridge.exists(path) { return path }
        }
        return nil
    }
}

/// Runs the apply flow off the main thread and publishes progress for the UI.
final class PasscodeApplyEngine: ObservableObject {
    @Published var lines: [String] = []
    @Published var running = false
    @Published var finished = false
    @Published var installed = false
    @Published var posterOpened = false
    @Published var savedToPhotos = false
    @Published var errorMessage: String?

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Passcode", isDirectory: true)
    }

    func reset() {
        guard !running else { return }
        lines = []
        finished = false
        installed = false
        posterOpened = false
        savedToPhotos = false
        errorMessage = nil
    }

    private func append(_ line: String) {
        if Thread.isMainThread {
            lines.append(line)
        } else {
            DispatchQueue.main.async { self.lines.append(line) }
        }
    }

    func apply(photo: UIImage, zoom: Double, angle: Double, offsetX: Double, offsetY: Double) {
        guard !running else { return }
        running = true
        finished = false
        installed = false
        posterOpened = false
        savedToPhotos = false
        errorMessage = nil
        lines = []

        let size = PasscodeRenderer.wallpaperSize()
        guard let rendered = PasscodeRenderer.render(photo: photo, zoom: zoom, angle: angle,
                                                     offsetX: offsetX, offsetY: offsetY,
                                                     targetSize: size) else {
            running = false
            finished = true
            errorMessage = "Не удалось подготовить изображение."
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let directory = PasscodeApplyEngine.directory
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                guard let png = rendered.pngData(), let jpeg = rendered.jpegData(compressionQuality: 0.95) else {
                    throw MediaError.encoding
                }
                let url = directory.appendingPathComponent("passcode_wallpaper.png")
                try png.write(to: url, options: .atomic)
                let jpegURL = directory.appendingPathComponent("passcode_wallpaper.jpg")
                try jpeg.write(to: jpegURL, options: .atomic)
                self.append("Обои отрисованы: \(Int(size.width)) × \(Int(size.height))")
                self.saveToPhotos(url)

                let report = PasscodeWallpaperInstaller.install(jpegData: jpeg, pixelSize: size) { line in
                    self.append(line)
                }
                DispatchQueue.main.async {
                    self.installed = report.installed
                    self.posterOpened = report.posterOpened
                    self.finished = true
                    self.running = false
                    if !report.installed {
                        self.errorMessage = "PosterBoard не принял обои. Отрисованная копия сохранена в «Фото» (если разрешено) — можно поставить вручную."
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                    self.finished = true
                    self.running = false
                }
            }
        }
    }

    private func saveToPhotos(_ url: URL) {
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                self.append("Фото: нет разрешения на добавление снимков — копия лежит в документах приложения")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
                DispatchQueue.main.async { self.savedToPhotos = true }
                self.append("Копия сохранена в Фото")
            } catch {
                self.append("Фото: \(error.localizedDescription)")
            }
        }
    }
}
