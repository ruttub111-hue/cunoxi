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
    var blurRadius: Double = 0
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

    var shape: ShapeLayerData?
    var gradient: GradientLayerData?
    var text: TextLayerData?
    var particles: ParticlesLayerData?
    var brush: BrushLayerData?
    var photo: PhotoLayerData?
    var video: VideoLayerData?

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
