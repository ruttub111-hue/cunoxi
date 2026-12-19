import SwiftUI

struct LivePreviewView: View {
    let layers: [WallpaperLayer]
    let imagesProvider: (String) -> UIImage?
    let supportsAOD: Bool
    var mediaDirectory: URL? = nil
    let onClose: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var state: PreviewState = .locked
    @State private var dragOffset: CGFloat = 0
    @State private var playing = true

    init(layers: [WallpaperLayer], imagesProvider: @escaping (String) -> UIImage?,
         supportsAOD: Bool, mediaDirectory: URL? = nil, initialState: PreviewState = .locked,
         onClose: @escaping () -> Void) {
        self.layers = layers
        self.imagesProvider = imagesProvider
        self.supportsAOD = supportsAOD
        self.mediaDirectory = mediaDirectory
        self.onClose = onClose
        _state = State(initialValue: initialState == .aod && !supportsAOD ? .locked : initialState)
    }

    var body: some View {
        GeometryReader { geo in
            let height = max(220, min(geo.size.height - 155, 790))
            let width = min(geo.size.width - 64, height * 393 / 852)
            let size = CGSize(width: width, height: width * 852 / 393)
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 18) {
                    HStack {
                        GlassIconButton(systemName: "xmark", action: onClose)
                        Spacer()
                        GlassIconButton(systemName: playing ? "pause.fill" : "play.fill") { playing.toggle() }
                    }.padding(.horizontal, 22)
                    Spacer(minLength: 0)
                    phone(size)
                    Text(caption).font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                    Spacer(minLength: 0)
                }.padding(.top, 8)
                if settings.petEnabled { PetOverlay().ignoresSafeArea() }
            }
        }
    }

    private func phone(_ size: CGSize) -> some View {
        ZStack {
            // Only the lock screen slides; the home wallpaper remains underneath.
            LayerStackView(layers: layers, state: .unlocked, imagesProvider: imagesProvider,
                showClock: false, isPlaying: playing, mediaDirectory: mediaDirectory)
            HomeScreenIcons().padding(.horizontal, size.width * 0.075)
                .padding(.top, size.height * 0.09).padding(.bottom, size.height * 0.045)
            if state != .unlocked {
                ZStack {
                    LayerStackView(layers: layers, state: state, imagesProvider: imagesProvider,
                        showClock: true, timeText: "9:41", isPlaying: playing, mediaDirectory: mediaDirectory)
                    if state == .locked {
                        VStack {
                            Spacer()
                            HStack {
                                Image(systemName: "flashlight.on.fill")
                                Spacer()
                                Image(systemName: "camera.fill")
                            }.font(.title3).padding(.horizontal, 30).padding(.bottom, 40)
                        }
                    }
                }.offset(y: dragOffset)
            }
            VStack {
                HStack {
                    if state == .unlocked { Text("9:41").font(.caption.bold()) }
                    Spacer()
                    if state != .aod {
                        HStack(spacing: 4) {
                            Image(systemName: "cellularbars"); Image(systemName: "wifi"); Image(systemName: "battery.100")
                        }.font(.caption2)
                    }
                }.padding(.horizontal, 22).padding(.top, 15)
                Spacer()
                if state != .aod { Capsule().fill(.white).frame(width: size.width * 0.32, height: 4).padding(.bottom, 9) }
            }.allowsHitTesting(false)
            if state != .aod {
                Capsule().fill(.black).frame(width: size.width * 0.3, height: 25)
                    .position(x: size.width / 2, y: 23).allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 42).stroke(.white.opacity(0.23), lineWidth: 4))
        .contentShape(RoundedRectangle(cornerRadius: 42))
        .gesture(DragGesture(minimumDistance: 12)
            .onChanged { value in
                if state == .locked { dragOffset = max(-size.height, min(0, value.translation.height)) }
            }
            .onEnded { value in
                withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                    if state == .locked && (value.translation.height < -65 || value.predictedEndTranslation.height < -150) {
                        state = .unlocked
                    } else if state == .unlocked && value.startLocation.y < 90 && value.translation.height > 55 {
                        state = .locked
                    }
                    dragOffset = 0
                }
            })
        .onTapGesture { if state == .aod { state = .locked } }
        .overlay(alignment: .trailing) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    state = supportsAOD && state != .aod ? .aod : .locked
                    dragOffset = 0
                }
            } label: {
                Capsule().fill(.gray.opacity(0.65)).frame(width: 5, height: 60)
                    .frame(width: 28, height: 86).contentShape(Rectangle())
            }.accessibilityLabel("Блокировка и AOD").offset(x: 18, y: -size.height * 0.22)
        }
    }

    private var caption: String {
        switch state {
        case .locked: return "Свайп вверх — разблокировать\nКнопка сбоку — \(supportsAOD ? "AOD" : "блокировка")"
        case .unlocked: return "Потяни вниз от верхнего края, чтобы вернуться к экрану блокировки"
        case .aod: return "Нажми на экран или боковую кнопку, чтобы выйти из AOD"
        }
    }
}

private struct HomeScreenIcons: View {
    private let colors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .indigo, .purple, .pink]
    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 15), count: 4), spacing: 18) {
                ForEach(0..<20) { index in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 15).fill(colors[index % colors.count].gradient)
                            .aspectRatio(1, contentMode: .fit)
                        Capsule().fill(.white.opacity(0.75)).frame(width: 25, height: 3)
                    }
                }
            }
            Spacer(minLength: 14)
            HStack(spacing: 16) {
                ForEach(0..<4) { index in
                    RoundedRectangle(cornerRadius: 15).fill(colors[(index * 2 + 1) % colors.count].gradient)
                        .aspectRatio(1, contentMode: .fit)
                }
            }.padding(12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
        }
    }
}
