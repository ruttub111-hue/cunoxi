import Foundation
import UIKit
import Compression

/// TelephonyUI directory layout verified against Swiss Knife buildPassthmFile (AGPL-3.0).
enum StudioThemeArchive {
    static func export(_ keys: [String: Data], language: String, bold: Bool) throws -> URL {
        guard !keys.isEmpty else { throw MediaError.encoding }
        let zip = SimpleZip()
        let language = normalizedLanguage(language)
        for directory in PasscodeTelephony.directoryNames {
            for digit in PasscodeKeypadLayout.keyOrder {
                guard let png = keys[digit] else { continue }
                for file in PasscodeTelephony.standardFileNames(key: digit, languages: [language], boldSuffixes: bold ? ["", "-bold"] : [""]) {
                    zip.add(name: directory + "/" + file, data: png)
                }
            }
            zip.add(name: directory + "/_big", data: Data())
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Tendies-\(UUID().uuidString).passthm")
        try zip.finalize().write(to: file, options: .atomic)
        return file
    }
    static func normalizedLanguage(_ input: String) -> String {
        let safe = input.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return safe.isEmpty ? "ru" : String(safe.prefix(12))
    }
    static func read(_ url: URL) throws -> [String: UIImage] {
        let data = try Data(contentsOf: url)
        guard data.count <= 64 * 1024 * 1024 else { throw MediaError.encoding }
        let files = ThemeZIP.read(data)
        var keys: [String: UIImage] = [:]
        for name in files.keys.sorted() where name.lowercased().hasSuffix(".png") {
            guard let bytes = files[name], let image = UIImage(data: bytes), image.size.width <= 4096, image.size.height <= 4096 else { continue }
            let file = URL(fileURLWithPath: name).lastPathComponent
            for digit in PasscodeKeypadLayout.keyOrder where keys[digit] == nil {
                if file == digit + ".png" || file.contains("-" + digit + "-") { keys[digit] = image; break }
            }
        }
        guard !keys.isEmpty else { throw NSError(domain: "Theme", code: 1, userInfo: [NSLocalizedDescriptionKey: "В архиве не найдены PNG клавиш. Поддерживаются ZIP/.passthm с методами Store и Deflate."]) }
        return keys
    }
}

/// Reads the central directory, including deflate and data-descriptor ZIPs. Never extracts paths to disk.
enum ThemeZIP {
    static func read(_ data: Data) -> [String: Data] {
        let b = [UInt8](data)
        guard b.count >= 22 else { return [:] }
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        var end: Int?
        for i in stride(from: b.count - 22, through: max(0, b.count - 65557), by: -1) {
            if u32(i) == 0x06054b50, i + 22 + u16(i + 20) == b.count { end = i; break }
        }
        guard let end, u16(end + 4) == 0, u16(end + 6) == 0 else { return [:] }
        let count = u16(end + 10)
        guard count <= 4096 else { return [:] }
        var position = u32(end + 16)
        var result: [String: Data] = [:]
        var total = 0
        for _ in 0..<count {
            guard position >= 0, position + 46 <= b.count, u32(position) == 0x02014b50 else { return [:] }
            let flags = u16(position + 8); let method = u16(position + 10)
            let compressed = u32(position + 20); let size = u32(position + 24)
            let nameLength = u16(position + 28); let extra = u16(position + 30); let comment = u16(position + 32)
            let local = u32(position + 42)
            guard flags & 1 == 0, (method == 0 || method == 8), size <= 16 * 1024 * 1024,
                  position + 46 + nameLength + extra + comment <= b.count,
                  local >= 0, local + 30 <= b.count, u32(local) == 0x04034b50 else { return [:] }
            let name = String(bytes: b[(position + 46)..<(position + 46 + nameLength)], encoding: .utf8) ?? ""
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard !name.isEmpty, !name.hasPrefix("/"), !name.split(separator: "/").contains(".."), !name.contains("\\"),
                  start <= b.count, compressed <= b.count - start else { return [:] }
            let source = Data(b[start..<(start + compressed)])
            let decoded: Data
            if method == 0 { guard compressed == size else { return [:] }; decoded = source }
            else if size == 0 { decoded = Data() }
            else {
                guard compressed > 0 else { return [:] }
                var output = [UInt8](repeating: 0, count: size)
                let written = output.withUnsafeMutableBufferPointer { destination in
                    source.withUnsafeBytes { input in
                        compression_decode_buffer(destination.baseAddress!, size, input.bindMemory(to: UInt8.self).baseAddress!, compressed, nil, COMPRESSION_ZLIB)
                    }
                }
                guard written == size else { return [:] }; decoded = Data(output)
            }
            guard SimpleZip.crc32(decoded) == UInt32(u32(position + 16)), result[name] == nil else { return [:] }
            total += decoded.count; guard total <= 128 * 1024 * 1024 else { return [:] }
            result[name] = decoded
            position += 46 + nameLength + extra + comment
        }
        return result
    }
}
