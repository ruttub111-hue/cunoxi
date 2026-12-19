import Foundation
import UIKit
import ImageIO

enum TendiesArchiveError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

struct ImportedTendies {
    let posters: [PasscodePoster]
    let lockPreview: Data?
    let homePreview: Data?
}

/// Portable descriptor packages are preserved, including their original CAML animations and assets.
/// ZIP paths are never used as system destinations; each descriptor receives an app-owned UUID.
enum TendiesArchive {
    static func read(_ url: URL) throws -> ImportedTendies {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 64 * 1024 * 1024 else {
            throw TendiesArchiveError.invalid("Пакет слишком большой: поддерживаются архивы до 64 МБ.")
        }
        return try parse(ThemeZIP.read(Data(contentsOf: url)), name: url.deletingPathExtension().lastPathComponent)
    }
    static func normalizedPath(_ path: String) throws -> String {
        guard !path.hasPrefix("/"), !path.contains("\\"), !path.contains(":"),
              !path.unicodeScalars.contains(where: { $0.value < 32 }), path.count <= 1024 else {
            throw TendiesArchiveError.invalid("В пакете найден неподдерживаемый путь.")
        }
        let parts = path.split(separator: "/").filter { $0 != "." }
        guard !parts.isEmpty, !parts.contains("..") else { throw TendiesArchiveError.invalid("Некорректная структура архива.") }
        return parts.joined(separator: "/")
    }
    static func parse(_ entries: [String: Data], name: String) throws -> ImportedTendies {
        guard !entries.isEmpty else { throw TendiesArchiveError.invalid("Архив повреждён или не поддерживается. Нужен ZIP/.tendies с методом Store или Deflate, без шифрования и ZIP64.") }
        var files: [String: Data] = [:]
        for (path, data) in entries where !path.hasSuffix("/") {
            let parts = path.split(separator: "/")
            if parts.contains("__MACOSX") || parts.last == ".DS_Store" || parts.last?.hasPrefix("._") == true { continue }
            let key = try normalizedPath(path)
            guard files[key] == nil else { throw TendiesArchiveError.invalid("В архиве повторяются имена файлов.") }
            files[key] = data
        }
        let marker = "com.apple.posterkit.role.identifier"
        let roots = files.keys.filter { $0 == marker || $0.hasSuffix("/" + marker) }.map { String($0.dropLast(marker.count)) }.sorted()
        if roots.isEmpty { return try legacyImages(files, name: name) }
        guard roots.count <= 20 else { throw TendiesArchiveError.invalid("В одном пакете поддерживается до 20 постеров.") }
        var posters: [PasscodePoster] = []
        var preview: Data?
        var home: Data?
        var usedIDs = Set<Int>()
        for root in roots {
            var descriptor: [String: Data] = [:]
            for (path, bytes) in files where path.hasPrefix(root) { descriptor[String(path.dropFirst(root.count))] = bytes }
            guard let role = descriptor[marker], String(data: role, encoding: .utf8)?.contains("PRPosterRole") == true,
                  descriptor["com.apple.posterkit.provider.descriptor.identifier"] != nil,
                  let provider = descriptor["providerInfo.plist"],
                  (try? PropertyListSerialization.propertyList(from: provider, options: [], format: nil)) != nil,
                  descriptor.keys.contains(where: { $0.hasSuffix("/Wallpaper.plist") || $0 == "Wallpaper.plist" }),
                  descriptor.keys.contains(where: { $0.lowercased().hasSuffix(".caml") }) else {
                throw TendiesArchiveError.invalid("В пакете нет полного descriptor PosterBoard. Проверь, что это готовые обои .tendies.")
            }
            try validateResources(descriptor)
            var id = Int.random(in: 10000...99999)
            while usedIDs.contains(id) { id = Int.random(in: 10000...99999) }
            usedIDs.insert(id)
            descriptor["com.apple.posterkit.provider.descriptor.identifier"] = Data(String(id).utf8)
            var displayName = name
            for path in descriptor.keys.sorted() where path.hasSuffix("Wallpaper.plist") || path.hasSuffix("com.apple.posterkit.provider.contents.userInfo") {
                guard let bytes = descriptor[path], var plist = try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil) as? [String: Any] else { continue }
                if path.hasSuffix("Wallpaper.plist") {
                    if let title = plist["name"] as? String, !title.isEmpty { displayName = String(title.prefix(160)) }
                    plist["identifier"] = id
                } else if let old = plist["wallpaperRepresentingIdentifier"] {
                    plist["wallpaperRepresentingIdentifier"] = old is NSNumber ? id as Any : String(id) as Any
                }
                descriptor[path] = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            }
            if posters.isEmpty {
                preview = bestPreview(descriptor, preferred: ["lock.png", "lock.jpg", "lock-frame-0.jpg", "0.jpg"])
                home = bestPreview(descriptor, preferred: ["home.png", "home.jpg", "home-frame-0.jpg"])
            }
            let poster = PasscodePoster(folderName: UUID().uuidString.uppercased(), posterID: id, displayName: displayName,
                files: descriptor.keys.sorted().map { PasscodePoster.File(path: $0, data: descriptor[$0]!) })
            posters.append(poster)
        }
        return ImportedTendies(posters: posters, lockPreview: preview, homePreview: home ?? preview)
    }
    private static func legacyImages(_ files: [String: Data], name: String) throws -> ImportedTendies {
        // v5-v7 exported PNG-only .tendies. Convert those to a genuine static descriptor.
        let roots = files.keys.filter { $0.split(separator: "/").count <= 2 }
        guard let lockPath = roots.first(where: { URL(fileURLWithPath: $0).lastPathComponent.lowercased() == "lock.png" }),
              let lock = files[lockPath], let size = imageSize(lock) else {
            throw TendiesArchiveError.invalid("Поддерживаются пакеты с descriptors и старые пакеты Tendies Maker с Lock.png. Подходящие обои не найдены.")
        }
        let homePath = roots.first { ["unlock.png", "home.png"].contains(URL(fileURLWithPath: $0).lastPathComponent.lowercased()) }
        let home = homePath.flatMap { files[$0] } ?? lock
        guard imageSize(home) != nil,
              let poster = PasscodePosterBuilder.make(lockPNG: lock, homePNG: home, pixelSize: size, name: name) else { throw MediaError.encoding }
        return ImportedTendies(posters: [poster], lockPreview: thumbnail(lock), homePreview: thumbnail(home))
    }
    private static func validateResources(_ files: [String: Data]) throws {
        for (path, data) in files where path.lowercased().hasSuffix(".caml") {
            guard let text = String(data: data, encoding: .utf8), !text.uppercased().contains("<!ENTITY"), !text.uppercased().contains("<!DOCTYPE") else {
                throw TendiesArchiveError.invalid("Не поддерживается формат CAML в файле \(URL(fileURLWithPath: path).lastPathComponent).")
            }
            let scanner = CAMLReferences()
            let parser = XMLParser(data: data); parser.shouldResolveExternalEntities = false; parser.delegate = scanner
            guard parser.parse() else { throw TendiesArchiveError.invalid("В пакете повреждён CAML: \(URL(fileURLWithPath: path).lastPathComponent).") }
            for encodedReference in scanner.references {
                let reference = encodedReference.removingPercentEncoding ?? encodedReference
                guard !reference.hasPrefix("/"), !reference.contains(":"), !reference.contains("\\") else { throw TendiesArchiveError.invalid("Пакет ссылается на внешние ресурсы. Нужен самодостаточный .tendies.") }
                var components = path.split(separator: "/").dropLast().map(String.init)
                for part in reference.split(separator: "/") {
                    if part == "." { continue }
                    if part == ".." {
                        guard !components.isEmpty else { throw TendiesArchiveError.invalid("Ресурс CAML выходит за пределы постера.") }
                        components.removeLast()
                    } else { components.append(String(part)) }
                }
                guard files[components.joined(separator: "/")] != nil else { throw TendiesArchiveError.invalid("В пакете отсутствует ресурс: \(URL(fileURLWithPath: reference).lastPathComponent).") }
            }
        }
    }
    private static func imageSize(_ data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber, let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              width.intValue > 1, height.intValue > 1, width.intValue <= 8192, height.intValue <= 8192 else { return nil }
        return CGSize(width: width.doubleValue, height: height.doubleValue)
    }
    private static func thumbnail(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 900] as CFDictionary) else { return nil }
        return UIImage(cgImage: image).pngData()
    }
    private static func bestPreview(_ files: [String: Data], preferred: [String]) -> Data? {
        for name in preferred {
            if let path = files.keys.sorted().first(where: { URL(fileURLWithPath: $0).lastPathComponent.lowercased() == name }), let data = files[path], let image = thumbnail(data) { return image }
        }
        for path in files.keys.sorted() where ["png", "jpg", "jpeg", "heic"].contains(URL(fileURLWithPath: path).pathExtension.lowercased()) {
            if let data = files[path], let image = thumbnail(data) { return image }
        }
        return nil
    }
    static func export(_ posters: [PasscodePoster], name: String) throws -> URL {
        guard !posters.isEmpty else { throw MediaError.encoding }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Tendies-\(UUID().uuidString).tendies")
        let writer = try TendiesZIPWriter(file)
        do {
            for poster in posters {
                for item in poster.files { try writer.add("descriptors/\(poster.folderName)/\(item.path)", data: item.data) }
            }
            try writer.finish()
        } catch { writer.close(); try? FileManager.default.removeItem(at: file); throw error }
        return file
    }
}

private final class CAMLReferences: NSObject, XMLParserDelegate {
    var references: [String] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        if let src = attributeDict["src"], !src.isEmpty { references.append(src) }
    }
}

// Stores each resource directly to a file, avoiding a second full in-memory copy of animation archives.
private final class TendiesZIPWriter {
    private struct Entry { let name: Data; let crc: UInt32; let size: UInt32; let offset: UInt32 }
    private let handle: FileHandle
    private var offset: UInt32 = 0
    private var entries: [Entry] = []
    init(_ file: URL) throws {
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw MediaError.encoding }
        handle = try FileHandle(forWritingTo: file)
    }
    deinit { close() }
    func close() { try? handle.close() }
    private func u16(_ value: UInt16) -> Data { var n = value.littleEndian; return withUnsafeBytes(of: &n) { Data($0) } }
    private func u32(_ value: UInt32) -> Data { var n = value.littleEndian; return withUnsafeBytes(of: &n) { Data($0) } }
    private func write(_ data: Data) throws {
        guard UInt64(offset) + UInt64(data.count) <= 64 * 1024 * 1024 else { throw TendiesArchiveError.invalid("Экспортированный пакет превышает лимит 64 МБ.") }
        try handle.write(contentsOf: data); offset += UInt32(data.count)
    }
    func add(_ path: String, data: Data) throws {
        let name = Data((try TendiesArchive.normalizedPath(path)).utf8)
        guard name.count <= Int(UInt16.max), data.count <= Int(UInt32.max) else { throw MediaError.encoding }
        let entry = Entry(name: name, crc: SimpleZip.crc32(data), size: UInt32(data.count), offset: offset)
        var header = Data()
        header.append(u32(0x04034b50)); header.append(u16(20)); header.append(u16(0x0800)); header.append(u16(0))
        header.append(u16(0)); header.append(u16(0x21)); header.append(u32(entry.crc)); header.append(u32(entry.size)); header.append(u32(entry.size))
        header.append(u16(UInt16(name.count))); header.append(u16(0)); header.append(name)
        try write(header); try write(data); entries.append(entry)
    }
    func finish() throws {
        guard entries.count <= Int(UInt16.max) else { throw MediaError.encoding }
        let start = offset
        for e in entries {
            var h = Data()
            h.append(u32(0x02014b50)); h.append(u16(20)); h.append(u16(20)); h.append(u16(0x0800)); h.append(u16(0))
            h.append(u16(0)); h.append(u16(0x21)); h.append(u32(e.crc)); h.append(u32(e.size)); h.append(u32(e.size))
            h.append(u16(UInt16(e.name.count))); h.append(u16(0)); h.append(u16(0)); h.append(u16(0)); h.append(u16(0)); h.append(u32(0)); h.append(u32(e.offset)); h.append(e.name)
            try write(h)
        }
        let length = offset - start
        var end = Data()
        end.append(u32(0x06054b50)); end.append(u16(0)); end.append(u16(0)); end.append(u16(UInt16(entries.count))); end.append(u16(UInt16(entries.count)))
        end.append(u32(length)); end.append(u32(start)); end.append(u16(0))
        try write(end); try handle.synchronize(); close()
    }
}
