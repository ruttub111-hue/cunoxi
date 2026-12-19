import SwiftUI

struct AddLayerMenu: View {
    let onSelect: (LayerKind) -> Void

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.05, blue: 0.1), .black],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Capsule()
                    .fill(.white.opacity(0.25))
                    .frame(width: 40, height: 5)
                    .padding(.top, 10)

                Text("Добавить слой")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.top, 10)
                    .padding(.bottom, 4)

                LiquidGlassCard {
                    VStack(spacing: 0) {
                        ForEach(Array(LayerKind.allCases.enumerated()), id: \.element) { index, kind in
                            Button {
                                onSelect(kind)
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: kind.systemIcon)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 30)
                                    Text(kind.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.white)
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.plain)
                            if index < LayerKind.allCases.count - 1 {
                                Divider().background(.white.opacity(0.12))
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)

                Spacer()
            }
        }
    }
}
