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
                            colors: [.white.opacity(0.55), .white.opacity(0.08)],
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
                .foregroundStyle(isActive ? .white : .white.opacity(0.7))
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.6)) : AnyShapeStyle(.ultraThinMaterial))
                )
                .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(format(value))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
                .tint(.white.opacity(0.9))
        }
    }
}
