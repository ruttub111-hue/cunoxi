import Foundation

/// Пишет валидный ZIP-архив методом "store" (без сжатия).
/// Не зависит от сторонних библиотек — важно для простой сборки в CI без разрешения пакетов.
final class SimpleZip {

    private struct Entry {
        let name: String
        let data: Data
        let crc32: UInt32
        let offset: UInt32
    }

    private var entries: [Entry] = []
    private var buffer = Data()

    func add(name: String, data: Data) {
        let crc = Self.crc32(data)
        let offset = UInt32(buffer.count)

        var local = Data()
        local.append(le32(0x04034b50))      // local file header signature
        local.append(le16(20))              // version needed
        local.append(le16(0))                // flags
        local.append(le16(0))                // method = store
        local.append(le16(0))                // mod time
        local.append(le16(0))                // mod date
        local.append(le32(crc))
        local.append(le32(UInt32(data.count)))
        local.append(le32(UInt32(data.count)))
        let nameData = Data(name.utf8)
        local.append(le16(UInt16(nameData.count)))
        local.append(le16(0))                // extra field length
        local.append(nameData)
        local.append(data)

        buffer.append(local)
        entries.append(Entry(name: name, data: data, crc32: crc, offset: offset))
    }

    func finalize() -> Data {
        var central = Data()
        for e in entries {
            let nameData = Data(e.name.utf8)
            central.append(le32(0x02014b50))
            central.append(le16(20))
            central.append(le16(20))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le32(e.crc32))
            central.append(le32(UInt32(e.data.count)))
            central.append(le32(UInt32(e.data.count)))
            central.append(le16(UInt16(nameData.count)))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le16(0))
            central.append(le32(0))
            central.append(le32(e.offset))
            central.append(nameData)
        }

        var end = Data()
        end.append(le32(0x06054b50))
        end.append(le16(0))
        end.append(le16(0))
        end.append(le16(UInt16(entries.count)))
        end.append(le16(UInt16(entries.count)))
        end.append(le32(UInt32(central.count)))
        end.append(le32(UInt32(buffer.count)))
        end.append(le16(0))

        var result = buffer
        result.append(central)
        result.append(end)
        return result
    }

    private func le16(_ v: UInt16) -> Data {
        var v = v.littleEndian
        return Data(bytes: &v, count: 2)
    }

    private func le32(_ v: UInt32) -> Data {
        var v = v.littleEndian
        return Data(bytes: &v, count: 4)
    }

    private static var crcTable: [UInt32] = {
        (0...255).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1 != 0) ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    fileprivate static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let index = (crc ^ UInt32(byte)) & 0xFF
            crc = (crc >> 8) ^ crcTable[Int(index)]
        }
        return crc ^ 0xFFFFFFFF
    }
}

/// Читает ZIP-архивы, записанные методом "store" (как пишет SimpleZip выше).
/// Не универсальный zip-ридер: архив со сжатием (deflate) не прочитает —
/// этого достаточно, потому что единственный источник таких файлов в этом
/// приложении — сам SimpleZip.
enum SimpleZipReader {
    static func readEntries(from data: Data) -> [String: Data] {
        var result: [String: Data] = [:]
        var offset = 0
        let bytes = [UInt8](data)

        func u16(_ at: Int) -> Int { Int(bytes[at]) | (Int(bytes[at + 1]) << 8) }
        func u32(_ at: Int) -> Int {
            Int(bytes[at]) | (Int(bytes[at + 1]) << 8) | (Int(bytes[at + 2]) << 16) | (Int(bytes[at + 3]) << 24)
        }

        while offset + 4 <= bytes.count {
            let signature = u32(offset)
            guard signature == 0x04034b50 else { break } // конец локальных записей
            guard bytes.count - offset >= 30,
                  u16(offset + 8) == 0,
                  u16(offset + 6) & 0x0009 == 0 else { return [:] }
            let compressedSize = u32(offset + 18)
            guard compressedSize == u32(offset + 22) else { return [:] }
            let nameLength = u16(offset + 26)
            let extraLength = u16(offset + 28)
            let nameStart = offset + 30
            let dataStart = nameStart + nameLength + extraLength
            guard nameLength > 0, dataStart <= bytes.count,
                  compressedSize <= bytes.count - dataStart else { return [:] }

            let nameData = Data(bytes[nameStart..<(nameStart + nameLength)])
            let name = String(data: nameData, encoding: .utf8) ?? ""
            let fileData = Data(bytes[dataStart..<(dataStart + compressedSize)])
            guard !name.isEmpty, result[name] == nil,
                  SimpleZip.crc32(fileData) == UInt32(u32(offset + 14)) else { return [:] }
            result[name] = fileData

            offset = dataStart + compressedSize
        }
        return result
    }
}
