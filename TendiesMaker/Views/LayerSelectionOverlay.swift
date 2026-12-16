import SwiftUI

struct LayerSelectionOverlay: View {
    @Binding var layer: WallpaperLayer
    let canvasSize: CGSize
    @State private var dragStart: LayerTransform?
    @State private var scaleStart: Double?
    @State private var rotationStart: Double?
    private let handles: [UnitPoint] = [.topLeading, .top, .topTrailing, .leading, .trailing, .bottomLeading, .bottom, .bottomTrailing]

    private var size: CGSize {
        let width = layer.shape?.width ?? (layer.kind == .text ? 0.6 : 1)
        let height = layer.shape?.height ?? (layer.kind == .text ? 0.12 : 1)
        return CGSize(width: max(28, canvasSize.width * width * layer.transform.scale),
                      height: max(28, canvasSize.height * height * layer.transform.scale))
    }

    var body: some View {
        ZStack {
            Rectangle().stroke(Color.accentColor, lineWidth: 1.5)
                .background(Color.clear).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if dragStart == nil { dragStart = layer.transform }
                        guard let start = dragStart else { return }
                        // Gesture coordinates are local to the rotated selection.
                        let angle = layer.transform.rotationDegrees * .pi / 180
                        let x = value.translation.width * cos(angle) - value.translation.height * sin(angle)
                        let y = value.translation.width * sin(angle) + value.translation.height * cos(angle)
                        layer.transform.x = min(1, max(0, start.x + x / canvasSize.width))
                        layer.transform.y = min(1, max(0, start.y + y / canvasSize.height))
                    }.onEnded { _ in dragStart = nil })
            ForEach(handles.indices, id: \.self) { index in
                Circle().fill(.white).frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                    .frame(width: 30, height: 30).contentShape(Circle())
                    .position(x: handles[index].x * size.width, y: handles[index].y * size.height)
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if scaleStart == nil { scaleStart = layer.transform.scale }
                            guard let start = scaleStart else { return }
                            let horizontal = handles[index].x != 0.5
                            let coordinate = horizontal ? handles[index].x : handles[index].y
                            let direction: CGFloat = coordinate < 0.5 ? -1 : 1
                            let distance = horizontal ? value.translation.width : value.translation.height
                            let delta = distance * direction / max(30, horizontal ? canvasSize.width : canvasSize.height)
                            layer.transform.scale = min(3, max(0.1, start + Double(delta) * 2))
                        }.onEnded { _ in scaleStart = nil })
            }
            Circle().fill(Color.accentColor).frame(width: 12, height: 12)
                .frame(width: 32, height: 32).contentShape(Circle())
                .position(x: size.width / 2, y: -25)
                .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                    if rotationStart == nil { rotationStart = layer.transform.rotationDegrees }
                    let angle = ((rotationStart ?? 0) + Double(value.translation.width)).truncatingRemainder(dividingBy: 360)
                    layer.transform.rotationDegrees = angle > 180 ? angle - 360 : angle < -180 ? angle + 360 : angle
                }.onEnded { _ in rotationStart = nil })
        }
        .frame(width: size.width, height: size.height)
        .rotationEffect(.degrees(layer.transform.rotationDegrees))
        .position(x: layer.transform.x * canvasSize.width, y: layer.transform.y * canvasSize.height)
        .simultaneousGesture(MagnificationGesture().onChanged { factor in
            if scaleStart == nil { scaleStart = layer.transform.scale }
            layer.transform.scale = min(3, max(0.1, (scaleStart ?? 1) * Double(factor)))
        }.onEnded { _ in scaleStart = nil })
        .accessibilityLabel("Выбранный слой: \(layer.name)")
    }
}
