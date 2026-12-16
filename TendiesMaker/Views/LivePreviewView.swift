import SwiftUI

/// Полноэкранная проверка "как получилось": настоящий жест свайпа вверх для
/// разблокировки (как на реальном iPhone) и кнопка сбоку корпуса для переключения
/// в режим AOD — чтобы не держать это только в сетке вкладок, а реально посмотреть.
struct LivePreviewView: View {
    let layers: [WallpaperLayer]
    let imagesProvider: (String) -> UIImage?
    let supportsAOD: Bool
    let onClose: () -> Void

    @State private var state: PreviewState = .locked
    @State private var dragOffset: CGFloat = 0
    @GestureState private var isDragging = false

    private let deviceSize = CGSize(width: 320, height: 660)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()

                ZStack {
                    deviceBody
                    LayerStackView(
                        layers: layers,
                        state: state,
                        imagesProvider: imagesProvider,
                        showClock: true,
                        timeText: currentTimeString
                    )
                    .frame(width: deviceSize.width, height: deviceSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
                    .offset(y: state == .unlocked ? -deviceSize.height : dragOffset)
                    .overlay(alignment: .bottom) {
                        if state == .locked {
                            swipeHint
                        }
                    }

                    // Динамический остров
                    Capsule().fill(Color.black).frame(width: 110, height: 32).offset(y: -deviceSize.height / 2 + 32)

                    // Боковая кнопка — переключает AOD, как реальная кнопка блокировки
                    sideButton
                }
                .frame(width: deviceSize.width, height: deviceSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 56, style: .continuous)
                        .stroke(.white.opacity(0.2), lineWidth: 6)
                )
                .gesture(
                    DragGesture()
                        .updating($isDragging) { _, s, _ in s = true }
                        .onChanged { value in
                            guard state == .locked else { return }
                            dragOffset = min(0, value.translation.height)
                        }
                        .onEnded { value in
                            guard state == .locked else { return }
                            if value.translation.height < -120 {
                                withAnimation(.spring(response: 0.35)) {
                                    state = .unlocked
                                    dragOffset = 0
                                }
                            } else {
                                withAnimation(.spring(response: 0.3)) { dragOffset = 0 }
                            }
                        }
                )

                captions
                Spacer()
            }

            VStack {
                HStack {
                    GlassIconButton(systemName: "xmark") { onClose() }
                    Spacer()
                    if state == .unlocked {
                        GlassIconButton(systemName: "lock.fill") {
                            withAnimation(.spring(response: 0.3)) { state = .locked }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                Spacer()
            }
        }
    }

    private var deviceBody: some View {
        RoundedRectangle(cornerRadius: 56, style: .continuous)
            .fill(Color.black)
    }

    private var sideButton: some View {
        HStack {
            Spacer()
            if supportsAOD {
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        state = (state == .aod) ? .locked : .aod
                    }
                } label: {
                    Capsule()
                        .fill(Color(white: 0.2))
                        .frame(width: 5, height: 70)
                }
                .offset(x: deviceSize.width / 2 + 4, y: -40)
            }
        }
    }

    private var swipeHint: some View {
        VStack(spacing: 6) {
            Capsule().fill(.white.opacity(0.7)).frame(width: 120, height: 4)
            Text("Проведите вверх, чтобы разблокировать")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.bottom, 14)
    }

    private var captions: some View {
        VStack(spacing: 4) {
            Text("Свайп вверх — разблокировать")
            if supportsAOD {
                Text("Кнопка сбоку корпуса — AOD")
            }
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.6))
    }

    private var currentTimeString: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date())
    }
}
