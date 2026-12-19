import SwiftUI
import UIKit

enum StudioMode: String, Codable { case image, circles }

struct StudioTransform: Codable, Equatable {
    var x: Double = 0
    var y: Double = 0
    var scale: Double = 1
    var angle: Double = 0
    var stretchX: Double = 1
    var stretchY: Double = 1
    var opacity: Double = 1
    static let identity = StudioTransform()
}

struct StudioImage: Identifiable {
    let id: UUID
    let image: UIImage
    var digit: String?
    var transform = StudioTransform()
    var hidden = false
    var usesCell = false
    init(image: UIImage, digit: String? = nil, id: UUID = UUID()) {
        self.id = id; self.image = image; self.digit = digit
    }
}

struct StudioSnapshot {
    var layers: [StudioImage] = []
    var mode: StudioMode = .image
    var selected: UUID?
    var stretched = false
    var unclip = false
}

@MainActor final class PasscodeStudio: ObservableObject {
    @Published var snapshot = StudioSnapshot()
    @Published var editing = false
    @Published private(set) var interacting = false
    @Published var editAll = false
    @Published private(set) var revision = 0
    @Published private(set) var undoCount = 0
    @Published private(set) var redoCount = 0
    @Published var storageError: String?
    private static let saveQueue = DispatchQueue(label: "com.tendiesmaker.studio-save")
    private var history: [StudioSnapshot] = []
    private var future: [StudioSnapshot] = []
    private var gestureSnapshot: StudioSnapshot?
    private var activeGestures = Set<String>()
    private var deltaMove = CGSize.zero
    private var deltaScale = 1.0
    private var deltaAngle = 0.0
    private var deltaStretch = CGSize(width: 1, height: 1)
    var layers: [StudioImage] { snapshot.layers.filter { snapshot.mode == .image ? $0.digit == nil : $0.digit != nil } }
    var selected: StudioImage? { snapshot.layers.first { $0.id == snapshot.selected } }
    func checkpoint() {
        history.append(snapshot); if history.count > 30 { history.removeFirst() }
        future.removeAll(); syncCounts()
    }
    func changed(save: Bool = true) {
        revision += 1
        guard save else { return }
        let value = snapshot
        Self.saveQueue.async { [weak self] in
            do { try StudioDraftStorage.save(value) }
            catch { DispatchQueue.main.async { self?.storageError = "Черновик не сохранился: \(error.localizedDescription)" } }
        }
    }
    func restoreDraft() {
        do {
            if let value = try StudioDraftStorage.load() { snapshot = value; changed(save: false); return }
            let old = PasscodeDraftStore.load()
            if let image = IndependentKeyRenderer.background(old.background, screen: StudioRenderer.canvas) { snapshot.layers.append(StudioImage(image: image)) }
            let pngs = IndependentKeyRenderer.render(old.keys, screen: CGSize(width: 1170, height: 2532))
            for (digit, data) in pngs {
                if let image = UIImage(data: data) { var layer = StudioImage(image: image, digit: digit); layer.usesCell = true; snapshot.layers.append(layer) }
            }
            snapshot.mode = old.keys.isEmpty ? .image : .circles; snapshot.selected = layers.last?.id
            if !snapshot.layers.isEmpty { changed() }
        } catch { storageError = "Не удалось прочитать черновик: \(error.localizedDescription)" }
    }
    func replaceWithKeys(_ images: [String: UIImage]) {
        checkpoint(); snapshot.layers.removeAll { $0.digit != nil }
        for digit in PasscodeKeypadLayout.keyOrder {
            if let image = images[digit] { var layer = StudioImage(image: image, digit: digit); layer.usesCell = true; snapshot.layers.append(layer) }
        }
        snapshot.mode = .circles; snapshot.selected = layers.first?.id; changed()
    }
    private func syncCounts() { undoCount = history.count; redoCount = future.count }
    func undo() { guard let old = history.popLast() else { return }; future.append(snapshot); snapshot = old; syncCounts(); changed() }
    func redo() { guard let next = future.popLast() else { return }; history.append(snapshot); snapshot = next; syncCounts(); changed() }
    func add(_ image: UIImage, digit: String?) {
        guard snapshot.layers.count < 100 else { storageError = "Достигнут предел: 100 слоёв."; return }
        checkpoint()
        let layer = StudioImage(image: image, digit: digit)
        // Adding to a selected digit replaces its photo, without populating other digits.
        if let digit { snapshot.layers.removeAll { $0.digit == digit } }
        snapshot.layers.append(layer); snapshot.selected = layer.id
        snapshot.mode = digit == nil ? .image : .circles
        editing = true; changed()
    }
    func select(_ id: UUID) { snapshot.selected = id; editing = true }
    func switchMode() { checkpoint(); snapshot.mode = snapshot.mode == .image ? .circles : .image; snapshot.selected = layers.last?.id; changed() }
    func beginGesture(_ kind: String = "move") { activeGestures.insert(kind); interacting = true; guard gestureSnapshot == nil else { return }; checkpoint(); gestureSnapshot = snapshot; deltaMove = .zero; deltaScale = 1; deltaAngle = 0; deltaStretch = CGSize(width: 1, height: 1) }
    func endGesture(_ kind: String = "move") { activeGestures.remove(kind); guard activeGestures.isEmpty else { return }; gestureSnapshot = nil; interacting = false; changed() }
    func gesture(move: CGSize? = nil, scale: Double? = nil, angle: Double? = nil, stretch: CGSize? = nil) {
        guard let start = gestureSnapshot else { return }
        if let move { deltaMove = move }; if let scale { deltaScale = scale }; if let angle { deltaAngle = angle }; if let stretch { deltaStretch = stretch }
        let move = deltaMove; let scale = deltaScale; let angle = deltaAngle; let stretch = deltaStretch
        for i in snapshot.layers.indices {
            let id = snapshot.layers[i].id
            guard (editAll && layers.contains(where: { $0.id == id })) || id == snapshot.selected,
                  let original = start.layers.first(where: { $0.id == id }) else { continue }
            var t = original.transform
            t.x = min(1500, max(-1500, t.x + Double(move.width)))
            t.y = min(1800, max(-1800, t.y + Double(move.height)))
            if abs(t.x) < 4 { t.x = 0 }; if abs(t.y) < 4 { t.y = 0 }
            t.scale = min(6, max(0.08, t.scale * scale))
            t.angle = (t.angle + angle).truncatingRemainder(dividingBy: 360)
            t.stretchX = min(5, max(0.08, t.stretchX * Double(stretch.width)))
            t.stretchY = min(5, max(0.08, t.stretchY * Double(stretch.height)))
            snapshot.layers[i].transform = t
        }
        changed(save: false)
    }
    func setOpacity(_ value: Double) {
        let ids = Set(layers.map(\.id))
        for i in snapshot.layers.indices where (editAll && ids.contains(snapshot.layers[i].id)) || snapshot.layers[i].id == snapshot.selected { snapshot.layers[i].transform.opacity = value }
        changed(save: false)
    }
    func resetTransform() {
        checkpoint()
        let ids = Set(layers.map(\.id))
        for i in snapshot.layers.indices where (editAll && ids.contains(snapshot.layers[i].id)) || snapshot.layers[i].id == snapshot.selected { snapshot.layers[i].transform = .identity }
        changed()
    }
    func delete(_ id: UUID) { checkpoint(); snapshot.layers.removeAll { $0.id == id }; snapshot.selected = layers.last?.id; changed() }
    func deleteAll() { checkpoint(); snapshot.layers.removeAll(); snapshot.selected = nil; changed() }
    func duplicate(_ id: UUID) {
        guard let original = snapshot.layers.first(where: { $0.id == id }) else { return }
        guard snapshot.layers.count < 100 else { storageError = "Достигнут предел: 100 слоёв."; return }
        checkpoint(); var copy = StudioImage(image: original.image, digit: original.digit); copy.transform = original.transform; copy.usesCell = original.usesCell
        copy.transform.x += 20; snapshot.layers.append(copy); snapshot.selected = copy.id; changed()
    }
    func move(_ id: UUID, by offset: Int) {
        guard let i = snapshot.layers.firstIndex(where: { $0.id == id }), snapshot.layers.indices.contains(i + offset) else { return }
        checkpoint(); snapshot.layers.swapAt(i, i + offset); changed()
    }
    func toggleHidden(_ id: UUID) { guard let i = snapshot.layers.firstIndex(where: { $0.id == id }) else { return }; checkpoint(); snapshot.layers[i].hidden.toggle(); changed() }
    func slice() {
        let current = snapshot
        guard let image = StudioRenderer.image(current, size: StudioRenderer.canvas), let cg = image.cgImage else { return }
        checkpoint(); snapshot.layers.removeAll { $0.digit != nil }
        let cell = PasscodeKeypadRenderer.layout(forCanvas: StudioRenderer.canvas)
        for digit in PasscodeKeypadLayout.keyOrder {
            let p = PasscodeKeypadLayout.gridPosition(for: digit)
            let rect = CGRect(x: CGFloat(p.column) * cell.cellSize.width, y: CGFloat(p.row) * cell.cellSize.height, width: cell.cellSize.width, height: cell.cellSize.height)
            if let cropped = cg.cropping(to: rect) {
                // Tile remains rectangular; the canvas and final renderer apply the same circle mask.
                var layer = StudioImage(image: UIImage(cgImage: cropped), digit: digit)
                layer.usesCell = true; layer.transform.stretchX = 1; snapshot.layers.append(layer)
            }
        }
        snapshot.mode = .circles; snapshot.selected = layers.first?.id; changed()
    }
    func flattenToImage() {
        guard let image = StudioRenderer.circlesImage(snapshot, size: StudioRenderer.canvas) else { return }
        checkpoint(); snapshot.layers.removeAll { $0.digit == nil }
        let layer = StudioImage(image: image); snapshot.layers.append(layer); snapshot.mode = .image; snapshot.selected = layer.id; changed()
    }
}

enum StudioRenderer {
    static let canvas = CGSize(width: 915, height: 1148)
    static func cell(_ digit: String, size: CGSize = canvas) -> CGRect {
        let layout = PasscodeKeypadRenderer.layout(forCanvas: size)
        let p = PasscodeKeypadLayout.gridPosition(for: digit)
        return layout.circleRect.offsetBy(dx: CGFloat(p.column) * layout.cellSize.width, dy: CGFloat(p.row) * layout.cellSize.height)
    }
    static func bounds(_ layer: StudioImage, stretched: Bool) -> CGRect {
        let target: CGRect
        if let digit = layer.digit, layer.usesCell {
            let p = PasscodeKeypadLayout.gridPosition(for: digit)
            let c = PasscodeKeypadRenderer.layout(forCanvas: canvas).cellSize
            target = CGRect(x: CGFloat(p.column) * c.width, y: CGFloat(p.row) * c.height, width: c.width, height: c.height)
        } else { target = layer.digit.map { cell($0) } ?? CGRect(origin: .zero, size: canvas) }
        let fit = min(target.width / max(layer.image.size.width, 1), target.height / max(layer.image.size.height, 1))
        let size = stretched && layer.digit == nil ? target.size : CGSize(width: layer.image.size.width * fit, height: layer.image.size.height * fit)
        return CGRect(x: target.midX - size.width / 2, y: target.midY - size.height / 2, width: size.width, height: size.height)
    }
    static func hitTest(_ point: CGPoint, layer: StudioImage, stretched: Bool) -> Bool {
        let r = bounds(layer, stretched: stretched); let t = layer.transform
        let dx = Double(point.x - r.midX) - t.x; let dy = Double(point.y - r.midY) - t.y
        let radians = -t.angle * .pi / 180
        let x = (dx * cos(radians) - dy * sin(radians)) / max(0.001, t.scale * t.stretchX)
        let y = (dx * sin(radians) + dy * cos(radians)) / max(0.001, t.scale * t.stretchY)
        return abs(x) <= Double(r.width / 2) && abs(y) <= Double(r.height / 2)
    }
    static func draw(_ layers: [StudioImage], in context: CGContext, stretched: Bool, unclip: Bool) {
        for layer in layers where !layer.hidden {
            context.saveGState()
            if let digit = layer.digit, !unclip { context.addEllipse(in: cell(digit)); context.clip() }
            let rect = bounds(layer, stretched: stretched); let t = layer.transform
            context.translateBy(x: rect.midX + t.x, y: rect.midY + t.y)
            context.rotate(by: t.angle * .pi / 180)
            context.scaleBy(x: t.scale * t.stretchX, y: t.scale * t.stretchY)
            layer.image.draw(in: CGRect(x: -rect.width / 2, y: -rect.height / 2, width: rect.width, height: rect.height), blendMode: .normal, alpha: t.opacity)
            context.restoreGState()
        }
    }
    private static func render(_ snapshot: StudioSnapshot, size: CGSize, circleMode: Bool) -> UIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { c in
            c.cgContext.scaleBy(x: size.width / canvas.width, y: size.height / canvas.height)
            draw(snapshot.layers.filter { circleMode ? $0.digit != nil : $0.digit == nil }, in: c.cgContext, stretched: snapshot.stretched, unclip: snapshot.unclip)
        }
    }
    static func image(_ snapshot: StudioSnapshot, size: CGSize) -> UIImage? { render(snapshot, size: size, circleMode: false) }
    static func circlesImage(_ snapshot: StudioSnapshot, size: CGSize) -> UIImage? { render(snapshot, size: size, circleMode: true) }
    static func keyPNGs(_ snapshot: StudioSnapshot, screen: CGSize) -> [String: Data] {
        guard snapshot.layers.contains(where: { !$0.hidden && (snapshot.mode == .image ? $0.digit == nil : $0.digit != nil) }) else { return [:] }
        let size = PasscodePhotoRenderer.keypadCanvasSize(forScreen: screen)
        guard let image = snapshot.mode == .image ? Self.image(snapshot, size: size) : Self.circlesImage(snapshot, size: size), let cg = image.cgImage else { return [:] }
        let layout = PasscodeKeypadRenderer.layout(forCanvas: size)
        let wanted = snapshot.mode == .image ? Set(PasscodeKeypadLayout.keyOrder) : Set(snapshot.layers.filter { !$0.hidden }.compactMap(\.digit))
        var result: [String: Data] = [:]
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        for digit in wanted {
            let p = PasscodeKeypadLayout.gridPosition(for: digit)
            let rect = CGRect(x: CGFloat(p.column) * layout.cellSize.width, y: CGFloat(p.row) * layout.cellSize.height, width: layout.cellSize.width, height: layout.cellSize.height)
            guard let tile = cg.cropping(to: rect) else { continue }
            let output = UIGraphicsImageRenderer(size: layout.cellSize, format: format).image { c in
                if !snapshot.unclip { c.cgContext.addEllipse(in: layout.circleRect); c.cgContext.clip() }
                UIImage(cgImage: tile).draw(in: CGRect(origin: .zero, size: layout.cellSize))
            }
            result[digit] = output.pngData()
        }
        return result
    }
}
