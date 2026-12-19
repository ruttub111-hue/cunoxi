import SwiftUI

/// A compact keypad artboard matching the supplied recording, without mock lock-screen chrome.
struct StudioCanvas: View {
    @ObservedObject var studio: PasscodeStudio
    let addPhoto: (String?) -> Void
    var body: some View {
        GeometryReader { geo in
            let factor = geo.size.width / StudioRenderer.canvas.width
            ZStack(alignment: .topLeading) {
                Color.black
                if studio.snapshot.mode == .circles || studio.layers.isEmpty {
                    ForEach(PasscodeKeypadLayout.keyOrder, id: \.self) { digit in
                        let r = StudioRenderer.cell(digit)
                        let content = studio.layers.filter { $0.digit == digit && !$0.hidden }
                        Button {
                            if let existing = content.last { studio.select(existing.id) } else { addPhoto(studio.snapshot.mode == .circles ? digit : nil) }
                        } label: {
                            Circle().fill(Color(white: 0.2)).overlay(Circle().stroke(.white.opacity(0.13)))
                                .overlay { if content.isEmpty && studio.snapshot.mode == .circles { Image(systemName: "plus").font(.title2.bold()).foregroundStyle(.gray) } }
                        }.buttonStyle(.plain).frame(width: r.width * factor, height: r.height * factor)
                            .position(x: r.midX * factor, y: r.midY * factor)
                            .accessibilityLabel("Фото клавиши \(digit)")
                    }
                }
                ForEach(studio.layers.filter { !$0.hidden }) { layer in
                    let r = StudioRenderer.bounds(layer, stretched: studio.snapshot.stretched)
                    let t = layer.transform
                    Image(uiImage: layer.image).resizable().frame(width: r.width * factor, height: r.height * factor)
                        .scaleEffect(x: t.scale * t.stretchX, y: t.scale * t.stretchY)
                        .rotationEffect(.degrees(t.angle))
                        .position(x: (r.midX + t.x) * factor, y: (r.midY + t.y) * factor)
                        .opacity(t.opacity)
                        .mask {
                            if let digit = layer.digit, !studio.snapshot.unclip {
                                let circle = StudioRenderer.cell(digit)
                                Circle().frame(width: circle.width * factor, height: circle.height * factor)
                                    .position(x: circle.midX * factor, y: circle.midY * factor)
                            } else { Rectangle().frame(width: geo.size.width, height: geo.size.height) }
                        }
                        .allowsHitTesting(false)
                }
                if studio.editing, studio.interacting, let selected = studio.selected {
                    if abs(selected.transform.x) < 4 { Rectangle().fill(.yellow.opacity(0.7)).frame(width: 0.5).position(x: geo.size.width / 2, y: geo.size.height / 2).allowsHitTesting(false) }
                    if abs(selected.transform.y) < 4 { Rectangle().fill(.yellow.opacity(0.7)).frame(height: 0.5).position(x: geo.size.width / 2, y: geo.size.height / 2).allowsHitTesting(false) }
                }
                if studio.editing, let layer = studio.selected, studio.layers.contains(where: { $0.id == layer.id }) {
                    selection(layer, factor: factor)
                }
            }.frame(width: geo.size.width, height: geo.size.height)
                .coordinateSpace(name: "studio-canvas")
                .onTapGesture(coordinateSpace: .local) { location in
                    guard studio.snapshot.mode == .image else { return }
                    let point = CGPoint(x: location.x / factor, y: location.y / factor)
                    if let layer = studio.layers.reversed().first(where: { !$0.hidden && StudioRenderer.hitTest(point, layer: $0, stretched: studio.snapshot.stretched) }) { studio.select(layer.id) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(studio.editing ? Color.cyan.opacity(0.3) : .white.opacity(0.14), lineWidth: 1))
        }.aspectRatio(StudioRenderer.canvas.width / StudioRenderer.canvas.height, contentMode: .fit)
    }
    private func movement(_ factor: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("studio-canvas")).onChanged { value in
            studio.beginGesture()
            studio.gesture(move: CGSize(width: value.translation.width / factor, height: value.translation.height / factor))
        }.onEnded { _ in studio.endGesture() }
    }
    private func selection(_ layer: StudioImage, factor: CGFloat) -> some View {
        let r = StudioRenderer.bounds(layer, stretched: studio.snapshot.stretched)
        let t = layer.transform
        let width = max(24, r.width * t.scale * t.stretchX * factor)
        let height = max(24, r.height * t.scale * t.stretchY * factor)
        return ZStack {
            Rectangle().fill(.clear).contentShape(Rectangle()).overlay(Rectangle().stroke(.cyan, lineWidth: 2))
                .gesture(movement(factor))
                .simultaneousGesture(MagnifyGesture().onChanged { v in studio.beginGesture("scale"); studio.gesture(scale: v.magnification) }.onEnded { _ in studio.endGesture("scale") })
                .simultaneousGesture(RotateGesture().onChanged { v in studio.beginGesture("rotate"); studio.gesture(angle: v.rotation.degrees) }.onEnded { _ in studio.endGesture("rotate") })
            // Side handles stretch one axis; the corner scales uniformly, and top-right rotates.
            capsule(vertical: true).position(x: 0, y: height / 2).gesture(stretch(horizontal: true, base: width))
            capsule(vertical: true).position(x: width, y: height / 2).gesture(stretch(horizontal: true, base: width))
            capsule(vertical: false).position(x: width / 2, y: height).gesture(stretch(horizontal: false, base: height))
            capsule(vertical: false).position(x: width / 2, y: 0).gesture(stretch(horizontal: false, base: height))
            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .padding(5).background(.cyan, in: Circle()).position(x: width, y: height)
                .gesture(DragGesture(coordinateSpace: .named("studio-canvas")).onChanged { v in
                    let center = CGPoint(x: (r.midX + t.x) * factor, y: (r.midY + t.y) * factor)
                    let start = hypot(v.startLocation.x - center.x, v.startLocation.y - center.y)
                    let current = hypot(v.location.x - center.x, v.location.y - center.y)
                    studio.beginGesture(); studio.gesture(scale: Double(current / max(1, start)))
                }.onEnded { _ in studio.endGesture() })
            Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .padding(5).background(.cyan, in: Circle()).position(x: width, y: 0)
                .gesture(DragGesture(coordinateSpace: .named("studio-canvas")).onChanged { v in
                    let center = CGPoint(x: (r.midX + t.x) * factor, y: (r.midY + t.y) * factor)
                    let start = atan2(v.startLocation.y - center.y, v.startLocation.x - center.x)
                    let current = atan2(v.location.y - center.y, v.location.x - center.x)
                    studio.beginGesture(); studio.gesture(angle: Double(current - start) * 180 / .pi)
                }.onEnded { _ in studio.endGesture() })
        }.frame(width: width, height: height).rotationEffect(.degrees(t.angle))
            .position(x: (r.midX + t.x) * factor, y: (r.midY + t.y) * factor)
    }
    private func capsule(vertical: Bool) -> some View {
        Capsule().fill(.white).frame(width: vertical ? 5 : 20, height: vertical ? 20 : 5)
            .padding(6).background(Color.cyan.opacity(0.001)).contentShape(Rectangle())
    }
    private func stretch(horizontal: Bool, base: CGFloat) -> some Gesture {
        DragGesture().onChanged { v in
            studio.beginGesture()
            let amount = max(0.08, 1 + (horizontal ? v.translation.width : v.translation.height) / max(20, base))
            studio.gesture(stretch: CGSize(width: horizontal ? amount : 1, height: horizontal ? 1 : amount))
        }.onEnded { _ in studio.endGesture() }
    }
}

struct StudioTrackpad: View {
    @ObservedObject var studio: PasscodeStudio
    var body: some View {
        RoundedRectangle(cornerRadius: 24).fill(Color(white: 0.13))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.cyan.opacity(studio.selected == nil ? 0.15 : 0.55), lineWidth: 1.5))
            .frame(height: 125).contentShape(RoundedRectangle(cornerRadius: 24))
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                studio.beginGesture(); studio.gesture(move: CGSize(width: v.translation.width * 2.5, height: v.translation.height * 2.5))
            }.onEnded { _ in studio.endGesture() })
            .simultaneousGesture(MagnifyGesture().onChanged { v in studio.beginGesture("scale"); studio.gesture(scale: v.magnification) }.onEnded { _ in studio.endGesture("scale") })
            .simultaneousGesture(RotateGesture().onChanged { v in studio.beginGesture("rotate"); studio.gesture(angle: v.rotation.degrees) }.onEnded { _ in studio.endGesture("rotate") })
            .accessibilityLabel("Панель управления. Перетаскивание, масштаб двумя пальцами и поворот выбранного слоя.")
    }
}
