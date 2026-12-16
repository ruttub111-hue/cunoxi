import SwiftUI

enum PreviewState: String, CaseIterable {
    case locked = "Блок"
    case unlocked = "Разблок"
    case aod = "AOD"
}

/// Рисует все слои проекта поверх друг друга в заданном состоянии (обычное/AOD),
/// с учётом того, какие слои в этом состоянии видны, их анимаций, и слоёв
/// "над часами" (эффект глубины). Используется и как живой канвас редактора,
/// и как источник для рендера в .tendies — поэтому превью 1:1 совпадает с экспортом.
struct LayerStackView: View {
    let layers: [WallpaperLayer]
    let state: PreviewState
    let imagesProvider: (String) -> UIImage?
    var showClock: Bool = true
    var timeText: String = ""

    private var belowClockLayers: [WallpaperLayer] {
        layers.filter { !($0.photo?.renderAboveClock ?? false) }
    }
    private var aboveClockLayers: [WallpaperLayer] {
        layers.filter { $0.photo?.renderAboveClock ?? false }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(belowClockLayers) { layer in
                    layerIfVisible(layer, in: geo.size)
                }
                if showClock {
                    clockView
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.22)
                }
                ForEach(aboveClockLayers) { layer in
                    layerIfVisible(layer, in: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .modifier(AODDimming(active: state == .aod))
        }
    }

    @ViewBuilder
    private var clockView: some View {
        Text(timeText)
            .font(.system(size: state == .aod ? 48 : 56, weight: .thin))
            .foregroundStyle(state == .aod ? .white.opacity(0.75) : .white)
    }

    @ViewBuilder
    private func layerIfVisible(_ layer: WallpaperLayer, in size: CGSize) -> some View {
        if layer.isVisible(in: state) {
            AnimatedLayerContainer(animation: layer.animation) {
                layerView(layer, in: size)
            }
            .position(
                x: layer.transform.x * size.width,
                y: layer.transform.y * size.height
            )
            .scaleEffect(layer.transform.scale)
            .rotationEffect(.degrees(layer.transform.rotationDegrees))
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

/// Оборачивает содержимое слоя лёгкой циклической анимацией (вращение, покачивание,
/// пульсация, сдвиг, мерцание, падение) — честно: это только для живого превью,
/// в статичный .tendies попадает один замороженный кадр этой анимации.
private struct AnimatedLayerContainer<Content: View>: View {
    let animation: LayerAnimation
    @ViewBuilder var content: Content

    var body: some View {
        if animation.type == .none {
            content
        } else {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let phase = animation.duration > 0 ? (t.truncatingRemainder(dividingBy: animation.duration)) / animation.duration : 0
                let angle = phase * 2 * .pi
                let strength = animation.strength

                content
                    .modifier(animationModifier(angle: angle, strength: strength))
            }
        }
    }

    private func animationModifier(angle: Double, strength: Double) -> some ViewModifier {
        LayerAnimationModifier(type: animation.type, angle: angle, strength: strength)
    }
}

private struct LayerAnimationModifier: ViewModifier {
    let type: LayerAnimationType
    let angle: Double
    let strength: Double

    func body(content: Content) -> some View {
        switch type {
        case .none:
            content
        case .rotate:
            content.rotationEffect(.radians(angle))
        case .sway:
            content.rotationEffect(.degrees(sin(angle) * strength * 20))
        case .pulse:
            content.scaleEffect(1 + sin(angle) * strength * 0.2)
        case .shiftX:
            content.offset(x: sin(angle) * strength * 40, y: 0)
        case .shiftY:
            content.offset(x: 0, y: sin(angle) * strength * 40)
        case .flicker:
            content.opacity(0.6 + (sin(angle) * 0.5 + 0.5) * strength.clampedUnit() * 0.4)
        case .fall:
            content.offset(y: (angle / (2 * .pi)) * strength * 200)
                .opacity(1 - (angle / (2 * .pi)))
        }
    }
}

private extension Double {
    func clampedUnit() -> Double { max(0, min(1, self)) }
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
        Group {
            if data.fitMode == .stretch {
                Image(uiImage: adjustedImage)
                    .resizable()
                    .frame(width: canvasSize.width, height: canvasSize.height)
            } else {
                Image(uiImage: adjustedImage)
                    .resizable()
                    .aspectRatio(contentMode: data.fitMode == .fit ? .fit : .fill)
                    .frame(width: canvasSize.width, height: canvasSize.height)
            }
        }
        .rotationEffect(.degrees(data.rotationDegrees))
        .blur(radius: data.blurRadius)
        .clipShape(RoundedRectangle(cornerRadius: data.cornerRadius, style: .continuous))
    }

    private var adjustedImage: UIImage {
        ImageAdjustments.apply(to: image, data: data) ?? image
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
