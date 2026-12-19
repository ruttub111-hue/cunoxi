import SwiftUI

struct BrushLayerView: View {
    let data: BrushLayerData
    let canvasSize: CGSize

    var body: some View {
        Canvas { context, _ in
            for stroke in data.strokes {
                guard stroke.count > 1 else { continue }
                var path = Path()
                path.move(to: CGPoint(x: stroke[0].x * canvasSize.width, y: stroke[0].y * canvasSize.height))
                for point in stroke.dropFirst() {
                    path.addLine(to: CGPoint(x: point.x * canvasSize.width, y: point.y * canvasSize.height))
                }
                context.stroke(
                    path,
                    with: .color(Color(hex: data.strokeColorHex)),
                    style: StrokeStyle(lineWidth: data.lineWidth, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}

/// Интерактивный холст для рисования пальцем — отдельно от BrushLayerView,
/// потому что тут нужен activeStroke и обработка жестов, а не просто отрисовка.
struct BrushDrawingCanvas: View {
    @Binding var data: BrushLayerData
    let canvasSize: CGSize
    @State private var currentStroke: [CGPoint] = []

    var body: some View {
        Canvas { context, _ in
            for stroke in data.strokes + [currentStroke] {
                guard stroke.count > 1 else { continue }
                var path = Path()
                path.move(to: CGPoint(x: stroke[0].x * canvasSize.width, y: stroke[0].y * canvasSize.height))
                for point in stroke.dropFirst() {
                    path.addLine(to: CGPoint(x: point.x * canvasSize.width, y: point.y * canvasSize.height))
                }
                context.stroke(
                    path,
                    with: .color(Color(hex: data.strokeColorHex)),
                    style: StrokeStyle(lineWidth: data.lineWidth, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let normalized = CGPoint(
                        x: value.location.x / canvasSize.width,
                        y: value.location.y / canvasSize.height
                    )
                    currentStroke.append(normalized)
                }
                .onEnded { _ in
                    if !currentStroke.isEmpty {
                        data.strokes.append(currentStroke)
                    }
                    currentStroke = []
                }
        )
    }
}
