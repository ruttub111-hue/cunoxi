import CoreGraphics
import Foundation

/// Раскладка цифровой клавиатуры код-пароля iOS: подписи под цифрами.
enum PasscodeKeypadLayout {
    static let subtexts: [String: String] = [
        "0": "+", "1": "", "2": "A B C", "3": "D E F", "4": "G H I", "5": "J K L",
        "6": "M N O", "7": "P Q R S", "8": "T U V", "9": "W X Y Z"
    ]

    /// Строки клавиатуры: 1-2-3, 4-5-6, 7-8-9, пусто-0-пусто.
    static let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", ""]
    ]

    /// Все десять цифр в порядке отрисовки (как в swiss-knife: 1…9, затем 0).
    static let keyOrder: [String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]

    static func subtext(for key: String) -> String { subtexts[key] ?? "" }

    static func gridPosition(for key: String) -> (row: Int, column: Int) {
        for (row, columns) in rows.enumerated() {
            if let column = columns.firstIndex(of: key) { return (row, column) }
        }
        return (3, 1)
    }
}

/// Фильтры, доступные в фоторедакторе экрана код-пароля.
enum PasscodePhotoFilter: String, CaseIterable, Identifiable, Codable, Hashable {
    case original, blackAndWhite, noir, sepia, vivid, cool, warm, fade

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Оригинал"
        case .blackAndWhite: return "Ч/Б"
        case .noir: return "Нуар"
        case .sepia: return "Сепия"
        case .vivid: return "Яркий"
        case .cool: return "Холодный"
        case .warm: return "Тёплый"
        case .fade: return "Выцветший"
        }
    }

    var systemIcon: String {
        switch self {
        case .original: return "circle.dashed"
        case .blackAndWhite: return "circle.lefthalf.filled"
        case .noir: return "moon.fill"
        case .sepia: return "sun.haze.fill"
        case .vivid: return "camera.filters"
        case .cool: return "snowflake"
        case .warm: return "flame.fill"
        case .fade: return "cloud.fill"
        }
    }
}

/// Как edited-фото вписывается в кадр: заполнить с обрезкой или вписать целиком.
enum PasscodePhotoFit: String, CaseIterable, Identifiable, Codable, Hashable {
    case fill, fit, stretch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fill: return "Заполнить"
        case .fit: return "Вписать"
        case .stretch: return "Растянуть"
        }
    }
}

/// Все настройки обработки фото для обоев и клавиш. Модель чистая (без UIKit),
/// поэтому её легко проверять юнит-тестами.
struct PasscodePhotoSettings: Codable, Equatable, Hashable {
    var sliceKeys: Bool? = nil // nil preserves decoding of v5 projects.
    var zoom: Double = 1.0
    var angle: Double = 0
    /// Поворот на 90°: 0…3 (по часовой стрелке).
    var quarterTurns: Int = 0
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false
    /// Сдвиг в долях кадра: ±0.5 = половина ширины/высоты.
    var offsetX: Double = 0
    var offsetY: Double = 0
    var fit: PasscodePhotoFit = .fill
    var filter: PasscodePhotoFilter = .original
    /// -0.5…0.5 (добавка к яркости в CIColorControls)
    var brightness: Double = 0
    /// -0.5…0.5 (контраст = 1 + значение)
    var contrast: Double = 0
    /// -1…1 (насыщенность = 1 + значение)
    var saturation: Double = 0
    /// -1 (холоднее)…1 (теплее), нейтраль ~6500K
    var temperature: Double = 0
    /// -1 (зеленее)…1 (пурпурнее)
    var tint: Double = 0

    static let neutral = PasscodePhotoSettings()

    static let zoomRange: ClosedRange<Double> = 1.0...4.0
    static let angleRange: ClosedRange<Double> = -180.0...180.0
    static let offsetRange: ClosedRange<Double> = -0.5...0.5
    static let brightnessRange: ClosedRange<Double> = -0.5...0.5
    static let contrastRange: ClosedRange<Double> = -0.5...0.5
    static let saturationRange: ClosedRange<Double> = -1.0...1.0
    static let temperatureRange: ClosedRange<Double> = -1.0...1.0
    static let tintRange: ClosedRange<Double> = -1.0...1.0

    /// Полный угол поворота: плавный доворот + кратные 90°.
    var totalAngle: Double { angle + Double(quarterTurns) * 90.0 }

    var isNeutral: Bool { self.normalized() == .neutral }

    /// Есть ли активные изменения цвета/фильтра (для подписи «изменено»).
    var hasColorEdits: Bool {
        filter != .original || brightness != 0 || contrast != 0 || saturation != 0 || temperature != 0 || tint != 0
    }

    /// Приводит значения к допустимым диапазонам. Возвращает исправленную копию.
    func normalized() -> PasscodePhotoSettings {
        var copy = self
        copy.zoom = PasscodePhotoSettings.clamp(zoom, to: Self.zoomRange)
        copy.angle = PasscodePhotoSettings.clamp(angle, to: Self.angleRange)
        copy.quarterTurns = ((quarterTurns % 4) + 4) % 4
        copy.offsetX = PasscodePhotoSettings.clamp(offsetX, to: Self.offsetRange)
        copy.offsetY = PasscodePhotoSettings.clamp(offsetY, to: Self.offsetRange)
        copy.brightness = PasscodePhotoSettings.clamp(brightness, to: Self.brightnessRange)
        copy.contrast = PasscodePhotoSettings.clamp(contrast, to: Self.contrastRange)
        copy.saturation = PasscodePhotoSettings.clamp(saturation, to: Self.saturationRange)
        copy.temperature = PasscodePhotoSettings.clamp(temperature, to: Self.temperatureRange)
        copy.tint = PasscodePhotoSettings.clamp(tint, to: Self.tintRange)
        return copy
    }

    mutating func normalize() { self = normalized() }

    mutating func reset() { self = .neutral }

    /// Поворот на 90°: direction = +1 по часовой, -1 против часовой.
    mutating func rotateQuarter(_ direction: Int) {
        quarterTurns = ((quarterTurns + direction) % 4 + 4) % 4
    }

    mutating func flipHorizontalAxis() { flipHorizontal.toggle() }

    mutating func flipVerticalAxis() { flipVertical.toggle() }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard !value.isNaN else { return range.lowerBound == 0 ? 0 : 0 }
        return min(range.upperBound, max(range.lowerBound, value))
    }
}

/// Пути и правила имён файлов кэша TelephonyUI (по мотивам swiss-knife).
enum PasscodeTelephony {
    static let cachesRoot = "/private/var/mobile/Library/Caches"
    /// Новые версии кэша первыми: сначала пробуем TelephonyUI-10, затем 9 и 8.
    static let directoryNames = ["TelephonyUI-10", "TelephonyUI-9", "TelephonyUI-8"]
    /// Для стандартных имён создаём варианты для русского и английского языков.
    static let standardLanguages = ["ru", "en"]
    /// Обычное и жирное начертание.
    static let boldSuffixes = ["", "-bold"]

    static func directoryPath(for name: String, root: String = cachesRoot) -> String {
        let base = root.hasSuffix("/") ? String(root.dropLast()) : root
        return base + "/" + name
    }

    /// Стандартные имена PNG, которые iOS ожидает увидеть в кэше для данной цифры.
    static func standardFileNames(key: String, languages: [String] = standardLanguages,
                                  boldSuffixes: [String] = boldSuffixes) -> [String] {
        let subtext = PasscodeKeypadLayout.subtext(for: key)
        var names: [String] = []
        for language in languages {
            for bold in boldSuffixes {
                if key == "0" {
                    names.append("\(language)-0---white\(bold).png")
                    names.append("\(language)-0-+--white\(bold).png")
                } else if key == "1" {
                    names.append("\(language)-1---white\(bold).png")
                } else {
                    names.append("\(language)-\(key)-\(subtext)--white\(bold).png")
                }
            }
        }
        return names
    }

    /// Существующие в кэше PNG, которые относятся к данной цифре (сканирование как в swiss-knife).
    static func existingMatches(fileNames: [String], key: String) -> [String] {
        let other = "other-2-\(key)--dark"
        let dashed = "-\(key)-"
        let underscored = "_\(key)_"
        let atSign = "_\(key)@"
        return fileNames.filter { name in
            let lower = name.lowercased()
            guard lower.hasSuffix(".png") else { return false }
            return lower.contains(other) || lower.contains(dashed) || lower.contains(underscored) || lower.contains(atSign)
        }
    }

    /// Все цели для одной цифры: существующие подходящие файлы + стандартные имена, без дублей.
    static func targetFileNames(forKey key: String, existing fileNames: [String],
                                languages: [String] = standardLanguages,
                                boldSuffixes: [String] = boldSuffixes) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for name in existingMatches(fileNames: fileNames, key: key) + standardFileNames(key: key, languages: languages, boldSuffixes: boldSuffixes) {
            if seen.insert(name).inserted { result.append(name) }
        }
        return result
    }

    /// Полная карта «цифра → имена файлов» для содержимого одного каталога TelephonyUI.
    static func targets(existing fileNames: [String], languages: [String] = standardLanguages,
                        boldSuffixes: [String] = boldSuffixes) -> [String: [String]] {
        var map: [String: [String]] = [:]
        for key in PasscodeKeypadLayout.keyOrder {
            map[key] = targetFileNames(forKey: key, existing: fileNames, languages: languages, boldSuffixes: boldSuffixes)
        }
        return map
    }
}

/// Запись о файле, который перезаписан (или создан) при применении темы.
struct PasscodeBackupRecord: Codable, Equatable, Identifiable {
    var id: String { targetPath }
    let targetPath: String
    /// Имя файла резервной копии в каталоге бэкапов; nil — файла до нас не было (мы его создали).
    let backupFileName: String?

    var wasCreatedByUs: Bool { backupFileName == nil }
}

/// Манифест применённой темы: что бэкапить и что удалять при восстановлении.
struct PasscodeThemeManifest: Codable, Equatable {
    var files: [PasscodeBackupRecord] = []
    var installedPosters: [String] = []
}
