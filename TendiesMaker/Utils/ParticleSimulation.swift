import UIKit

/// Shared by the editor and every exported frame. The 8-second phase is exactly periodic.
enum ParticleSimulation {
    static let duration = 8.0
    static func image(data: ParticlesLayerData, size: CGSize, time: Double) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { output in
            let context = output.cgContext
            let density = min(1, max(0, data.density.isFinite ? data.density : 0))
            let speed = min(1, max(0, data.speed.isFinite ? data.speed : 0))
            let count = Int(density * 220)
            let phase = ((time / duration).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
            let factor = size.width / 393
            for index in 0..<count {
                var random = SeededGenerator(seed: UInt64(index + 1) &* 7919)
                let depth = Double(index % 3) / 2
                let x = Double.random(in: 0...1, using: &random)
                let start = Double.random(in: 0...1, using: &random)
                let offset = Double.random(in: 0...(2 * .pi), using: &random)
                let radius = (Double.random(in: 0.6...1.35, using: &random) + depth * 1.65) * factor
                let cycles = 1 + Int(speed * 2) + (index % 3 == 2 ? 1 : 0)
                let progress = (start + phase * Double(cycles)).truncatingRemainder(dividingBy: 1)
                let sway = sin(phase * 2 * .pi + offset) * (4 + 9 * depth) * factor
                let px = x * size.width + sway
                let py = progress * (size.height + 24 * factor) - 12 * factor
                let alpha = 0.32 + depth * 0.25
                context.saveGState()
                switch data.style {
                case .snow:
                    // Soft near flakes, small distant specks. No snowflake emoji or square confetti.
                    let colors = [UIColor.white.withAlphaComponent(alpha).cgColor, UIColor.white.withAlphaComponent(alpha * 0.8).cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
                    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                        context.drawRadialGradient(gradient, startCenter: CGPoint(x: px, y: py), startRadius: 0,
                            endCenter: CGPoint(x: px, y: py), endRadius: radius * 1.7, options: [])
                    }
                case .rain:
                    context.setStrokeColor(UIColor.white.withAlphaComponent(alpha).cgColor)
                    context.setLineWidth(max(0.5, factor * 0.7))
                    context.move(to: CGPoint(x: px, y: py)); context.addLine(to: CGPoint(x: px - 3 * factor, y: py + 16 * factor)); context.strokePath()
                case .stars:
                    context.setFillColor(UIColor.white.withAlphaComponent(alpha * (0.65 + 0.35 * sin(phase * 2 * .pi + offset))).cgColor)
                    context.fillEllipse(in: CGRect(x: px, y: start * size.height, width: radius, height: radius))
                case .confetti:
                    let colors: [UIColor] = [.systemPink, .systemYellow, .systemCyan, .systemGreen]
                    context.translateBy(x: px, y: py); context.rotate(by: phase * 2 * .pi + offset)
                    context.setFillColor(colors[index % colors.count].withAlphaComponent(0.8).cgColor)
                    context.fill(CGRect(x: -radius, y: -radius, width: radius, height: radius * 2.5))
                }
                context.restoreGState()
            }
        }
    }
}
