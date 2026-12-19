import SwiftUI
import UIKit
import CoreMotion

struct PetMotion {
    var position = CGPoint(x: 120, y: 180)
    var velocity = CGVector(dx: 120, dy: 0)
    var jumpTime: TimeInterval = 0

    mutating func step(dt: TimeInterval, area: CGRect, halfSize: CGFloat,
                       gravity: CGVector, autoJump: Bool) {
        guard dt.isFinite, dt > 0, area.width > halfSize * 2, area.height > halfSize * 2 else { return }
        let delta = CGFloat(min(dt, 1.0 / 30.0))
        velocity.dx = max(-1800, min(1800, velocity.dx + gravity.dx * delta))
        velocity.dy = max(-1800, min(1800, velocity.dy + gravity.dy * delta))
        position.x += velocity.dx * delta
        position.y += velocity.dy * delta
        let left = area.minX + halfSize, right = area.maxX - halfSize
        let top = area.minY + halfSize, floor = area.maxY - halfSize
        if position.x < left { position.x = left; velocity.dx = abs(velocity.dx) * 0.8 }
        if position.x > right { position.x = right; velocity.dx = -abs(velocity.dx) * 0.8 }
        if position.y < top { position.y = top; velocity.dy = abs(velocity.dy) * 0.75 }
        if position.y > floor {
            position.y = floor
            velocity.dy = abs(velocity.dy) > 85 ? -abs(velocity.dy) * 0.62 : 0
            velocity.dx *= 0.98
        }
        jumpTime += Double(delta)
        if autoJump && jumpTime > 2.2 && position.y > floor - 4 {
            velocity.dy = -520
            velocity.dx = velocity.dx >= 0 ? 150 : -150
            jumpTime = 0
        }
    }
}

enum GhostArtwork {
    private final class ResourceMarker: NSObject {}

    static var resourceURL: URL? {
        Bundle(for: ResourceMarker.self).url(forResource: "GhostReference", withExtension: "jpg")
    }

    // Remove only the black background connected to the border; keep the dark face.
    static let image: UIImage? = {
        guard let url = resourceURL,
              let source = UIImage(contentsOfFile: url.path), let cg = source.cgImage else { return nil }
        let width = cg.width, height = cg.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return nil }
        var visited = [Bool](repeating: false, count: width * height)
        var queue: [Int] = []
        func enqueue(_ p: Int) {
            guard !visited[p] else { return }
            visited[p] = true
            let i = p * 4
            if max(pixels[i], max(pixels[i + 1], pixels[i + 2])) < 45 { queue.append(p) }
        }
        for x in 0..<width { enqueue(x); enqueue((height - 1) * width + x) }
        for y in 0..<height { enqueue(y * width); enqueue(y * width + width - 1) }
        var cursor = 0
        while cursor < queue.count {
            let p = queue[cursor]; cursor += 1
            pixels[p * 4] = 0; pixels[p * 4 + 1] = 0; pixels[p * 4 + 2] = 0; pixels[p * 4 + 3] = 0
            let x = p % width, y = p / width
            if x > 0 { enqueue(p - 1) }; if x + 1 < width { enqueue(p + 1) }
            if y > 0 { enqueue(p - width) }; if y + 1 < height { enqueue(p + width) }
        }
        // Artwork occupies the middle of the supplied square reference.
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let output = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let cropped = output.cropping(to: CGRect(x: width / 3, y: height / 3 - height / 30,
                width: width * 11 / 30, height: height * 14 / 30)) else { return nil }
        return UIImage(cgImage: cropped)
    }()
}

struct PetOverlay: UIViewRepresentable {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> ThrowingPetView { ThrowingPetView() }
    func updateUIView(_ view: ThrowingPetView, context: Context) {
        view.petSize = CGFloat(settings.petSize)
        view.gravityEnabled = settings.petGravity
        view.autoJump = !reduceMotion
        view.setRunning(settings.petEnabled && scenePhase == .active)
    }
    static func dismantleUIView(_ view: ThrowingPetView, coordinator: ()) { view.setRunning(false) }
}

final class ThrowingPetView: UIView {
    var petSize: CGFloat = 76
    var gravityEnabled = true
    var autoJump = true
    private let sprite = UIImageView(image: GhostArtwork.image)
    private let motion = CMMotionManager()
    private var simulation = PetMotion()
    private var displayLink: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var dragging = false
    private var dragStart = CGPoint.zero
    private var initialized = false
    private var running = false
    private var accelerometer = CGVector(dx: 0, dy: 1)
    private var lastShake: CFTimeInterval = 0

    private final class TickProxy: NSObject {
        weak var owner: ThrowingPetView?
        init(_ owner: ThrowingPetView) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) { owner?.tick(link) }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        sprite.contentMode = .scaleAspectFit
        sprite.layer.magnificationFilter = .nearest
        sprite.layer.minificationFilter = .nearest
        sprite.layer.shadowColor = UIColor.black.cgColor
        sprite.layer.shadowOpacity = 0.25
        sprite.layer.shadowRadius = 8
        sprite.accessibilityLabel = "Призрак. Перетащи и отпусти, чтобы бросить."
        sprite.isAccessibilityElement = true
        addSubview(sprite)
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(jump)))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        running && sprite.frame.insetBy(dx: -8, dy: -8).contains(point)
    }

    func setRunning(_ enabled: Bool) {
        guard enabled != running else { return }
        running = enabled
        isHidden = !enabled
        if enabled {
            let link = CADisplayLink(target: TickProxy(self), selector: #selector(TickProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            displayLink = link
            lastTime = 0
            if motion.isAccelerometerAvailable {
                motion.accelerometerUpdateInterval = 1.0 / 30
                motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
                    guard let self, let a = data?.acceleration,
                          a.x.isFinite, a.y.isFinite, a.z.isFinite else { return }
                    self.accelerometer = CGVector(dx: a.x, dy: -a.y)
                    if self.gravityEnabled, abs(a.x) + abs(a.y) + abs(a.z) > 3,
                       CACurrentMediaTime() - self.lastShake > 1 {
                        self.simulation.velocity = CGVector(dx: 300 * a.x, dy: -600)
                        self.lastShake = CACurrentMediaTime()
                    }
                }
            }
        } else {
            displayLink?.invalidate(); displayLink = nil
            motion.stopAccelerometerUpdates()
            dragging = false
        }
    }

    private func tick(_ link: CADisplayLink) {
        let dt = lastTime == 0 ? 1.0 / 60 : link.timestamp - lastTime
        lastTime = link.timestamp
        let area = bounds.inset(by: UIEdgeInsets(top: safeAreaInsets.top + 6, left: 8,
                                                 bottom: safeAreaInsets.bottom + 8, right: 8))
        guard area.width > petSize, area.height > petSize else { return }
        if !initialized {
            simulation.position = CGPoint(x: area.midX, y: area.minY + petSize)
            initialized = true
        }
        if !dragging {
            let tilted = abs(accelerometer.dx) + abs(accelerometer.dy) > 0.1
            let gravity = gravityEnabled ? (tilted
                ? CGVector(dx: accelerometer.dx * 900, dy: accelerometer.dy * 900)
                : CGVector(dx: 0, dy: 900)) : CGVector.zero
            simulation.step(dt: dt, area: area, halfSize: petSize / 2, gravity: gravity,
                            autoJump: autoJump && gravityEnabled && gravity.dy > 100)
        }
        sprite.bounds = CGRect(x: 0, y: 0, width: petSize, height: petSize)
        sprite.center = simulation.position
        sprite.transform = CGAffineTransform(rotationAngle: max(-0.3, min(0.3, simulation.velocity.dx / 1500)))
    }

    @objc private func jump() {
        simulation.velocity.dy = -650
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            dragging = true
            dragStart = simulation.position
            simulation.velocity = .zero
        case .changed:
            let delta = gesture.translation(in: self)
            simulation.position = CGPoint(x: max(petSize / 2, min(bounds.width - petSize / 2, dragStart.x + delta.x)),
                y: max(petSize / 2, min(bounds.height - petSize / 2, dragStart.y + delta.y)))
        case .ended:
            let speed = gesture.velocity(in: self)
            simulation.velocity = CGVector(dx: max(-1800, min(1800, speed.x)), dy: max(-1800, min(1800, speed.y)))
            dragging = false
        case .cancelled, .failed:
            dragging = false; simulation.velocity = .zero
        default: break
        }
    }
    deinit { displayLink?.invalidate(); motion.stopAccelerometerUpdates() }
}
