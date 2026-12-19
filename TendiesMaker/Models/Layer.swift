import SwiftUI

enum LayerKind: String, Codable, CaseIterable {
    case shape, gradient, text, particles, brush, photo, video

    var title: String {
        switch self {
        case .shape: return "Фигура"
        case .gradient: return "Градиент"
        case .text: return "Текст"
        case .particles: return "Частицы"
        case .brush: return "Кисть"
        case .photo: return "Фото"
        case .video: return "Видео"
        }
    }

    var systemIcon: String {
        switch self {
        case .shape: return "square.on.square"
        case .gradient: return "circle.lefthalf.filled"
        case .text: return "textformat"
        case .particles: return "snowflake"
        case .brush: return "paintbrush.fill"
        case .photo: return "photo"
        case .video: return "video.fill"
        }
    }
}

enum ShapeKind: String, Codable, CaseIterable {
    case rectangle, circle, roundedRectangle, triangle
}

enum ParticleStyle: String, Codable, CaseIterable {
    case snow, rain, stars, confetti

    var title: String {
        switch self {
        case .snow: return "Снег"
        case .rain: return "Дождь"
        case .stars: return "Звёзды"
        case .confetti: return "Конфетти"
        }
    }
}

/// Фильтр изображения — применяется поверх обычной цветокоррекции.
enum PhotoFilter: String, Codable, CaseIterable, Hashable {
    case original, blackAndWhite, blackAndWhiteContrast, sepia

    var title: String {
        switch self {
        case .original: return "Оригинал"
        case .blackAndWhite: return "ЧБ"
        case .blackAndWhiteContrast: return "ЧБ контраст"
        case .sepia: return "Сепия"
        }
    }
}

/// Как фото вписывается в свою рамку на холсте.
enum PhotoFitMode: String, Codable, CaseIterable, Hashable {
    case fit, fill, stretch

    var title: String {
        switch self {
        case .fit: return "Вписать"
        case .fill: return "Заполнить"
        case .stretch: return "Растянуть"
        }
    }
}

/// Анимация слоя — лёгкая, циклическая, применяется в превью и переживает в экспорт
/// только как статичный кадр (как и частицы — живые обои не длятся сами по себе
/// без приложения-хоста, честно см. README).
enum LayerAnimationType: String, Codable, CaseIterable, Hashable {
    case none, rotate, sway, pulse, shiftX, shiftY, flicker, fall

    var title: String {
        switch self {
        case .none: return "Нет"
        case .rotate: return "Вращение"
        case .sway: return "Покачивание"
        case .pulse: return "Пульсация"
        case .shiftX: return "Сдвиг по X"
        case .shiftY: return "Сдвиг по Y"
        case .flicker: return "Мерцание"
        case .fall: return "Падение"
        }
    }
}

struct LayerAnimation: Codable, Equatable, Hashable {
    var type: LayerAnimationType = .none
    var duration: Double = 0.5   // секунды на один цикл
    var strength: Double = 0.2   // 0...1, амплитуда эффекта
}

/// Общие параметры положения слоя на холсте (0...1 — доля от размера холста,
/// так слой одинаково ложится на любое разрешение экрана).
struct LayerTransform: Codable, Equatable, Hashable {
    var x: Double = 0.5
    var y: Double = 0.5
    var scale: Double = 1.0
    var rotationDegrees: Double = 0
}

struct ShapeLayerData: Codable, Equatable, Hashable {
    var kind: ShapeKind = .roundedRectangle
    var width: Double = 0.4     // доля ширины холста
    var height: Double = 0.2
    var cornerRadius: Double = 24
    var colorHex: String = "#3B82F6"
    var opacity: Double = 1.0
}

struct GradientLayerData: Codable, Equatable, Hashable {
    var colorHexTop: String = "#0F2027"
    var colorHexBottom: String = "#2C5364"
    var angleDegrees: Double = 180
    var opacity: Double = 1.0
}

struct TextLayerData: Codable, Equatable, Hashable {
    var text: String = "Текст"
    var fontSize: Double = 44
    var colorHex: String = "#FFFFFF"
    var bold: Bool = true
    var alignment: String = "center" // "leading"/"center"/"trailing"
}

struct ParticlesLayerData: Codable, Equatable, Hashable {
    var style: ParticleStyle = .snow
    var density: Double = 0.5   // 0...1
    var speed: Double = 0.5     // 0...1
}

struct BrushLayerData: Codable, Equatable, Hashable {
    var strokeColorHex: String = "#FFFFFF"
    var lineWidth: Double = 6
    /// Нормализованные (0...1) точки пути, по подпутям — рисунок сохраняется как
    /// набор линий, а не как растровая картинка, чтобы оставался редактируемым.
    var strokes: [[CGPoint]] = []
}

struct PhotoLayerData: Codable, Equatable, Hashable {
    /// Храним файл картинки рядом с проектом, тут — только имя файла.
    var fileName: String
    var rotationDegrees: Double = 0
    var brightness: Double = 0
    var contrast: Double = 0
    var saturation: Double = 0
    var temperature: Double = 0   // -1 (холоднее) ... 1 (теплее)
    var tint: Double = 0          // -1 (зеленее) ... 1 (пурпурнее)
    var blurRadius: Double = 0
    var filter: PhotoFilter = .original
    var fitMode: PhotoFitMode = .fill
    var cornerRadius: Double = 0
    var mirrorHorizontal: Bool?
    var mirrorVertical: Bool?
    /// Честно: это сегментация людей через Vision (VNGeneratePersonSegmentationRequest) —
    /// работает только для людей в кадре и только приблизительно по краям волос/меха;
    /// это не универсальное удаление фона для любого объекта.
    var backgroundRemoved: Bool = false
    /// Рисовать этот слой поверх текста времени (эффект "глубины" как на живых обоях
    /// Apple, где человек оказывается перед часами).
    var renderAboveClock: Bool = false
}

struct VideoLayerData: Codable, Equatable, Hashable {
    /// Видео-обои — только метаданные и превью-кадр; само проигрывание живого видео
    /// как обоев средствами iOS не реализовано (система не даёт держать видео как
    /// живые обои без джейлбрейка/стороннего рантайма) — честно показываю это как
    /// статичный превью-кадр с пометкой "видео".
    var fileName: String
    var thumbnailFileName: String?
}

struct WallpaperLayer: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var kind: LayerKind
    var isVisible: Bool = true
    var transform: LayerTransform = LayerTransform()
    var animation: LayerAnimation = LayerAnimation()

    /// Показывать слой в каждом из трёх состояний экрана по отдельности
    /// (аналог переключателей "Показывать: Заблокирован/Разблокирован/AOD").
    var showOnLocked: Bool = true
    var showOnUnlocked: Bool = true
    var showOnAOD: Bool = true

    var shape: ShapeLayerData?
    var gradient: GradientLayerData?
    var text: TextLayerData?
    var particles: ParticlesLayerData?
    var brush: BrushLayerData?
    var photo: PhotoLayerData?
    var video: VideoLayerData?

    func isVisible(in state: PreviewState) -> Bool {
        guard isVisible else { return false }
        switch state {
        case .locked: return showOnLocked
        case .unlocked: return showOnUnlocked
        case .aod: return showOnAOD
        }
    }

    static func makeDefault(kind: LayerKind) -> WallpaperLayer {
        var layer = WallpaperLayer(name: kind.title, kind: kind)
        switch kind {
        case .shape: layer.shape = ShapeLayerData()
        case .gradient: layer.gradient = GradientLayerData()
        case .text: layer.text = TextLayerData()
        case .particles: layer.particles = ParticlesLayerData()
        case .brush: layer.brush = BrushLayerData()
        case .photo: layer.photo = PhotoLayerData(fileName: "")
        case .video: layer.video = VideoLayerData(fileName: "")
        }
        return layer
    }
}

extension Color {
    init(hex: String) {
        var hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexString = hexString.replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        Scanner(string: hexString).scanHexInt64(&rgb)
        let r = Double((rgb & 0xFF0000) >> 16) / 255
        let g = Double((rgb & 0x00FF00) >> 8) / 255
        let b = Double(rgb & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
