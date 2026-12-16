import SwiftUI

/// Честно по масштабу: это лёгкая декоративная анимация на SwiftUI (TimelineView),
/// не частицный движок уровня игрового рендера — для обоев этого достаточно,
/// но под сотни/тысячи частиц на слабых устройствах не рассчитано.
struct ParticlesLayerView: View {
    let data: ParticlesLayerData
    let canvasSize: CGSize
    var isPlaying: Bool = true

    private var particleCount: Int {
        Int(20 + min(1, max(0, data.density.isFinite ? data.density : 0)) * 120)
    }

    private var seeds: [Particle] {
        (0..<particleCount).map { i in
            var generator = SeededGenerator(seed: UInt64(i) &+ 1)
            return Particle(
                x: Double.random(in: 0...1, using: &generator),
                startY: Double.random(in: -0.2...1.0, using: &generator),
                size: Double.random(in: 2...6, using: &generator),
                speedFactor: Double.random(in: 0.6...1.4, using: &generator),
                phase: Double.random(in: 0...1, using: &generator)
            )
        }
    }

    var body: some View {
        TimelineView(.animation(paused: !isPlaying)) { timeline in
            Canvas { context, size in
                let t = isPlaying ? timeline.date.timeIntervalSinceReferenceDate : 0
                let speed = 0.05 + data.speed * 0.4

                for particle in seeds {
                    let progress = (particle.startY + t * speed * particle.speedFactor)
                        .truncatingRemainder(dividingBy: 1.4)
                    let y = progress * size.height
                    let sway = sin((t + particle.phase * 10) * 1.5) * (data.style == .snow ? 8 : 2)
                    let x = particle.x * size.width + sway

                    let rect = CGRect(x: x, y: y, width: particle.size, height: particle.size)
                    switch data.style {
                    case .snow, .stars:
                        context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.85)))
                    case .rain:
                        let line = Path { p in
                            p.move(to: CGPoint(x: x, y: y))
                            p.addLine(to: CGPoint(x: x, y: y + 14))
                        }
                        context.stroke(line, with: .color(.white.opacity(0.5)), lineWidth: 1.5)
                    case .confetti:
                        context.fill(
                            Path(rect),
                            with: .color(confettiColor(for: Int(particle.phase * 100)))
                        )
                    }
                }
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .allowsHitTesting(false)
    }

    private func confettiColor(for seed: Int) -> Color {
        let palette: [Color] = [.red, .yellow, .blue, .green, .pink, .orange]
        return palette[seed % palette.count]
    }
}

private struct Particle {
    let x: Double
    let startY: Double
    let size: Double
    let speedFactor: Double
    let phase: Double
}

/// Детерминированный генератор случайных чисел — чтобы частицы не "прыгали"
/// на новый набор позиций при каждой перерисовке вьюхи.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}
