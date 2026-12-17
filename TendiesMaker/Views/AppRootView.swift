import SwiftUI
import AVKit

struct AppRootView: View {
    @StateObject private var settings = AppSettings()
    @StateObject private var projects = ProjectsStore()
    @StateObject private var collection = WallpaperCollectionStore()
    @StateObject private var lock = PasscodeLockController()
    @State private var tab = 1
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            SettingsView(store: projects)
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }.tag(0)
            ProjectsListView(store: projects)
                .tabItem { Label("Обои", systemImage: "photo.stack.fill") }.tag(1)
            CollectionsView()
                .tabItem { Label("Коллекции", systemImage: "square.grid.3x3.fill") }.tag(2)
            PasscodeView()
                .tabItem { Label("Пасскод", systemImage: "lock.fill") }.tag(3)
        }
        .tint(settings.accent)
        .environment(\.locale, Locale(identifier: "ru_RU"))
        .environmentObject(settings)
        .environmentObject(collection)
        .environmentObject(lock)
        .allowsHitTesting(!lock.locked)
        .accessibilityHidden(lock.locked)
        .task {
            // Warm the JPEG decoding and flood fill away from the first Settings tap.
            _ = await Task.detached(priority: .utility) { GhostArtwork.image }.value
        }
        .overlay {
            if settings.petEnabled { PetOverlay().environmentObject(settings).ignoresSafeArea() }
        }
        .overlay {
            if lock.locked {
                PasscodeLockScreen().environmentObject(lock)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { projects.flush() }
            if phase == .background { lock.lockWhenBackgrounded() }
            if phase == .active { lock.refresh() }
        }
        .onChange(of: lock.locked) { _, locked in
            if locked { projects.storageError = nil }
        }
        .alert("Не удалось сохранить проект", isPresented: Binding(
            get: { projects.storageError != nil }, set: { if !$0 { projects.storageError = nil } }
        )) { Button("ОК") { projects.storageError = nil } } message: { Text(projects.storageError ?? "") }
    }
}

struct MenuBackground: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var photo: UIImage?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let url = settings.backgroundURL, settings.backgroundIsVideo {
                    LoopingVideo(url: url).allowsHitTesting(false)
                } else if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                } else {
                    RadialGradient(colors: [settings.accent.opacity(0.12), .black],
                        center: .topTrailing, startRadius: 0, endRadius: 620)
                }
                Color.black.opacity(settings.backgroundURL == nil ? 0 : 0.45)
                BrushLayerView(data: settings.drawing, canvasSize: geo.size).allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .task(id: settings.backgroundName) {
            guard !settings.backgroundIsVideo, let url = settings.backgroundURL else { photo = nil; return }
            let image: UIImage? = await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(returning: UIImage(contentsOfFile: url.path))
                }
            }
            guard !Task.isCancelled else { return }
            photo = image
        }
    }
}

struct LoopingVideo: UIViewRepresentable {
    let url: URL
    @Environment(\.scenePhase) private var phase
    func makeUIView(context: Context) -> PlayerSurface { PlayerSurface(url: url) }
    func updateUIView(_ view: PlayerSurface, context: Context) {
        view.setURL(url)
        if phase == .active { view.player.play() } else { view.player.pause() }
    }
    static func dismantleUIView(_ view: PlayerSurface, coordinator: ()) { view.player.pause() }
}

final class PlayerSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var currentURL: URL?
    init(url: URL) {
        super.init(frame: .zero)
        (layer as? AVPlayerLayer)?.player = player
        (layer as? AVPlayerLayer)?.videoGravity = .resizeAspectFill
        player.isMuted = true
        setURL(url)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func setURL(_ url: URL) {
        guard currentURL != url else { return }
        player.pause(); looper = nil; player.removeAllItems()
        currentURL = url
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
    }
}
