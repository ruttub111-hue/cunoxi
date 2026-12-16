import SwiftUI

/// Карточка в стиле "жидкого стекла": полупрозрачный блюр + тонкая светлая обводка + мягкая тень.
struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 28
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.16), .white.opacity(0.03)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.25), radius: 20, x: 0, y: 10)
    }
}

/// Стеклянная круглая кнопка (для переключателей режима/иконок)
struct GlassIconButton: View {
    let systemName: String
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isActive ? Color.white : Color.accentColor)
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.6)) : AnyShapeStyle(.ultraThinMaterial))
                )
                .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
        }
    }
}

/// Слайдер с подписью, обёрнутый под общий стиль
struct GlassSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: (Double) -> String = { String(format: "%.0f", $0) }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(width: 100, alignment: .leading)
            Slider(value: $value, in: range)
                .accessibilityLabel(title)
            Text(format(value))
                .font(.caption.monospacedDigit().weight(.medium))
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(width: 58, height: 32)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        }
        .padding(.vertical, 7)
    }
}

struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty {
                Text(title.uppercased()).font(.caption.weight(.semibold))
                    .tracking(1.3).foregroundStyle(.secondary).padding(.leading, 6)
            }
            LiquidGlassCard { VStack(alignment: .leading, spacing: 10) { content } }
        }
    }
}
