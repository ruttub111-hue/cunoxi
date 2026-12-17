import SwiftUI

/// Круглая «крутилка»: значение меняется перетаскиванием бегунка по дуге 270°.
/// Двойное касание возвращает значение по умолчанию.
struct PasscodeDial: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    var tint: Color = .accentColor
    var format: (Double) -> String = { String(format: "%.2f", $0) }

    private let startDegrees = 135.0
    private let sweepDegrees = 270.0

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / span))
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = max(1, side / 2 - 14)
            let knobAngle = (startDegrees + sweepDegrees * fraction) * .pi / 180
            let knob = CGPoint(x: center.x + CGFloat(cos(knobAngle)) * radius,
                               y: center.y + CGFloat(sin(knobAngle)) * radius)
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(.white.opacity(0.12), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(startDegrees))
                    .padding(14)
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(startDegrees))
                    .padding(14)
                Circle()
                    .fill(.white.opacity(0.06))
                    .padding(26)
                VStack(spacing: 2) {
                    Text(title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(format(value))
                        .font(.footnote.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 24)
                .allowsHitTesting(false)
                Circle()
                    .fill(.white)
                    .frame(width: 18, height: 18)
                    .overlay(Circle().stroke(tint, lineWidth: 3))
                    .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                    .position(knob)
                    .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        update(location: gesture.location, center: center)
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 150)
        .frame(maxWidth: .infinity)
        .simultaneousGesture(
            TapGesture(count: 2).onEnded { _ in value = defaultValue }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 40
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }

    private func update(location: CGPoint, center: CGPoint) {
        let dx = Double(location.x - center.x)
        let dy = Double(location.y - center.y)
        guard dx != 0 || dy != 0 else { return }
        let degrees = atan2(dy, dx) * 180 / .pi
        var rel = degrees - startDegrees
        while rel < 0 { rel += 360 }
        while rel >= 360 { rel -= 360 }
        // rel лежит на дуге в пределах 0…270°. Оставшаяся четверть — разрыв внизу:
        // в нём бегунок прилипает к ближайшему краю дуги.
        if rel > sweepDegrees {
            rel = rel > 315 ? 0 : sweepDegrees
        }
        let newFraction = min(1, max(0, rel / sweepDegrees))
        value = range.lowerBound + newFraction * (range.upperBound - range.lowerBound)
    }
}
