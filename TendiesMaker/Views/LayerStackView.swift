import SwiftUI

enum PreviewState: String, CaseIterable {
    case locked = "Блок"
    case unlocked = "Разблок"
    case aod = "AOD"
}

/// Рисует все слои проекта поверх друг друга в заданном состоянии (обычное/AOD).
/// Используется и как живой канвас редактора, и как источник для рендера в .tendies
/// (через ImageRenderer) — поэтому то, что видно в редакторе, 1:1 совпадает с экспортом.
struct LayerStackView: View {
    let layers: [WallpaperLayer]
    let state: PreviewState
    let imagesProvider: (String) -> UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(layers) { layer in
                    if layer.isVisible {
                        layerView(layer, in: geo.size)
                            .position(
                                x: layer.transform.x * geo.size.width,
                                y: layer.transform.y * geo.size.height
                            )
                            .scaleEffect(layer.transform.scale)
                            .rotationEffect(.degrees(layer.transform.rotationDegrees))
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            // В режиме AOD всё приглушаем — так ведёт себя настоящий Always-On Display
            .modifier(AODDimming(active: state == .aod))
        }
    }

    @ViewBuilder
    private func layerView(_ layer: WallpaperLayer, in size: CGSize) -> some View {
        switch layer.kind {
        case .shape:
            if let d = layer.shape { ShapeLayerView(data: d, canvasSize: size) }
        case .gradient:
            if let d = layer.gradient { GradientLayerView(data: d, canvasSize: size) }
        case .text:
            if let d = layer.text { TextLayerView(data: d) }
        case .particles:
            if let d = layer.particles { ParticlesLayerView(data: d, canvasSize: size) }
        case .brush:
            if let d = layer.brush { BrushLayerView(data: d, canvasSize: size) }
        case .photo:
            if let d = layer.photo, let image = imagesProvider(d.fileName) {
                PhotoLayerView(data: d, image: image, canvasSize: size)
            }
        case .video:
            if let d = layer.video {
                VideoLayerPlaceholderView(data: d, image: d.thumbnailFileName.flatMap(imagesProvider))
            }
        }
    }
}

private struct AODDimming: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content
            .saturation(active ? 0.15 : 1.0)
            .brightness(active ? -0.55 : 0)
    }
}

// MARK: - Отдельные вьюхи под каждый тип слоя

private struct ShapeLayerView: View {
    let data: ShapeLayerData
    let canvasSize: CGSize

    var body: some View {
        Group {
            switch data.kind {
            case .rectangle:
                Rectangle().fill(Color(hex: data.colorHex))
            case .roundedRectangle:
                RoundedRectangle(cornerRadius: data.cornerRadius, style: .continuous)
                    .fill(Color(hex: data.colorHex))
            case .circle:
                Circle().fill(Color(hex: data.colorHex))
            case .triangle:
                Triangle().fill(Color(hex: data.colorHex))
            }
        }
        .opacity(data.opacity)
        .frame(width: data.width * canvasSize.width, height: data.height * canvasSize.height)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GradientLayerView: View {
    let data: GradientLayerData
    let canvasSize: CGSize

    var body: some View {
        let radians = data.angleDegrees * .pi / 180
        LinearGradient(
            colors: [Color(hex: data.colorHexTop), Color(hex: data.colorHexBottom)],
            startPoint: UnitPoint(x: 0.5 - cos(radians) * 0.5, y: 0.5 - sin(radians) * 0.5),
            endPoint: UnitPoint(x: 0.5 + cos(radians) * 0.5, y: 0.5 + sin(radians) * 0.5)
        )
        .opacity(data.opacity)
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}

private struct TextLayerView: View {
    let data: TextLayerData

    var body: some View {
        Text(data.text)
            .font(.system(size: data.fontSize, weight: data.bold ? .bold : .regular))
            .foregroundStyle(Color(hex: data.colorHex))
            .multilineTextAlignment(
                data.alignment == "leading" ? .leading :
                data.alignment == "trailing" ? .trailing : .center
            )
    }
}

private struct PhotoLayerView: View {
    let data: PhotoLayerData
    let image: UIImage
    let canvasSize: CGSize

    var body: some View {
        Image(uiImage: adjustedImage)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: canvasSize.width, height: canvasSize.height)
            .rotationEffect(.degrees(data.rotationDegrees))
            .blur(radius: data.blurRadius)
            .clipped()
    }

    private var adjustedImage: UIImage {
        ImageAdjustments.apply(
            to: image,
            brightness: data.brightness,
            contrast: data.contrast,
            saturation: data.saturation
        ) ?? image
    }
}

private struct VideoLayerPlaceholderView: View {
    let data: VideoLayerData
    let image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.black.opacity(0.6)
            }
            Image(systemName: "play.circle.fill")
                .font(.system(size: 50))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}
