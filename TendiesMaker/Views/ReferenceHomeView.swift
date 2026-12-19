import SwiftUI
import UIKit
import Darwin

enum DeviceIdentity {
    static var hardware: String {
        var size = 0
        guard sysctlbyname("hw.machine", nil, &size, nil, 0) == 0, size > 0 else { return UIDevice.current.model }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.machine", &bytes, &size, nil, 0) == 0 else { return UIDevice.current.model }
        return String(cString: bytes)
    }
    static let models: [String: String] = [
        "iPhone11,8": "iPhone XR", "iPhone11,2": "iPhone XS", "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max",
        "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro", "iPhone12,5": "iPhone 11 Pro Max",
        "iPhone12,8": "iPhone SE (2)", "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13", "iPhone14,2": "iPhone 13 Pro",
        "iPhone14,3": "iPhone 13 Pro Max", "iPhone14,6": "iPhone SE (3)", "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus", "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max",
        "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus", "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max", "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone18,3": "iPhone 17", "iPhone18,1": "iPhone 17 Pro", "iPhone18,2": "iPhone 17 Pro Max"
    ]
    static var detectedName: String { models[hardware] ?? hardware }
}

struct ReferenceHomeView: View {
    @ObservedObject var projects: ProjectsStore
    @EnvironmentObject private var settings: AppSettings
    @AppStorage("device.display.model") private var model = ""
    @AppStorage("device.photo.revision") private var portraitRevision = 0
    @State private var tab: ForgeTab = .home
    @State private var destination: ForgeFeature?
    @State private var query = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var displayed: String { model.isEmpty ? DeviceIdentity.detectedName : model }

    var body: some View {
        Group {
            switch tab {
            case .home: home
            case .tools: tools
            case .settings: SettingsView(store: projects)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .fullScreenCover(item: $destination) { feature in
            switch feature {
            case .wallpaper: WallpapersHubView(projects: projects, onClose: { destination = nil })
            case .passcode: PasscodeView(onClose: { destination = nil })
            case .customDisplay:
                NavigationStack { CustomDisplayView(onClose: { destination = nil }) }
            case .collections:
                CollectionsView(title: "Каталог обоев", onClose: { destination = nil })
            case .statusBar:
                StatusBarDraftView(onClose: { destination = nil })
            case .therminal:
                TherminalDraftView(onClose: { destination = nil })
            case .dynamicIsland:
                DynamicIslandDraftView(onClose: { destination = nil })
            }
        }
    }

    private var home: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    NavigationLink { DeviceAppearanceView() } label: {
                        ForgeDeviceHero(model: displayed)
                            .overlay(alignment: .topTrailing) {
                                CreatorBadge().padding(12).allowsHitTesting(false)
                            }
                    }.buttonStyle(ForgePressStyle()).id(portraitRevision)
                    HStack(alignment: .center, spacing: 12) {
                        ForgeMark().frame(width: 33, height: 32)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("PocketForge").font(.system(size: 29, weight: .bold, design: .rounded)).tracking(-0.9)
                            Text("\(displayed) · iOS \(UIDevice.current.systemVersion)")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 10) {
                        shortcut(.passcode)
                        shortcut(.wallpaper)
                        shortcut(.customDisplay)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Button { destination = .wallpaper } label: {
                            ForgeWallpaperTile().frame(height: 190)
                        }.buttonStyle(ForgePressStyle())
                        Button { destination = .customDisplay } label: {
                            VStack(alignment: .leading, spacing: 15) {
                                Image(systemName: "iphone").font(.system(size: 28, weight: .light))
                                Spacer(minLength: 5)
                                Text("Custom\nDisplay").font(.system(size: 21, weight: .semibold)).tracking(-0.5)
                                HStack {
                                    Text("Разрешение").font(.system(size: 11)).foregroundStyle(.secondary)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                                }
                            }.padding(18).frame(maxWidth: .infinity, minHeight: 190, maxHeight: 190, alignment: .leading)
                                .forgeSurface()
                        }.buttonStyle(ForgePressStyle())
                    }
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { tab = .tools }
                    } label: {
                        HStack {
                            Text("Все инструменты").font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.right").font(.system(size: 14, weight: .medium))
                        }.padding(.vertical, 10)
                    }.buttonStyle(ForgePressStyle())
                }.padding(.horizontal, 20).padding(.bottom, 16)
            }
            .background { forgeBackground }
            .toolbar(.hidden, for: .navigationBar)
        }.tint(.white)
    }

    private var tools: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Инструменты").font(.system(size: 32, weight: .bold)).tracking(-1)
                            Text("Твоё устройство. Твои настройки.").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        ForgeMark().frame(width: 30, height: 30)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Поиск", text: $query).autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .accessibilityLabel("Очистить поиск")
                        }
                    }.padding(15).forgeSurface(radius: 18)
                    LazyVStack(spacing: 12) {
                        ForEach(filteredFeatures) { feature in
                            Button { destination = feature } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: feature.icon).font(.system(size: 21, weight: .regular)).frame(width: 34)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(feature.title).font(.system(size: 17, weight: .semibold))
                                        Text(feature.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).forgeSurface()
                            }.buttonStyle(ForgePressStyle())
                        }
                        if filteredFeatures.isEmpty {
                            ContentUnavailableView.search(text: query)
                        }
                    }
                    NavigationLink { DeviceAppearanceView() } label: {
                        HStack {
                            Image(systemName: "iphone").frame(width: 34)
                            Text("Цвет и модель iPhone").font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(18).forgeSurface()
                    }.buttonStyle(ForgePressStyle())
                }.padding(20)
            }.background { forgeBackground }.toolbar(.hidden, for: .navigationBar)
        }.tint(.white)
    }
    private var filteredFeatures: [ForgeFeature] {
        ForgeFeature.allCases.filter {
            query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ($0.title + " " + $0.subtitle).localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
    private var forgeBackground: some View {
        MenuBackground(neutralDefault: true)
    }
    private func shortcut(_ feature: ForgeFeature) -> some View {
        Button { destination = feature } label: {
            VStack(spacing: 10) {
                Image(systemName: feature.icon).font(.system(size: 22, weight: .regular))
                Text(feature.title).font(.system(size: 11, weight: .medium)).multilineTextAlignment(.center).lineLimit(2)
            }.padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 88).forgeSurface(radius: 20)
        }.buttonStyle(ForgePressStyle())
    }
    private var dock: some View {
        HStack(spacing: 6) {
            ForEach(ForgeTab.allCases) { item in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { tab = item }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: item.icon).font(.system(size: 17, weight: .medium))
                        Text(item.title).font(.system(size: 10, weight: .medium))
                    }.frame(maxWidth: .infinity).padding(.vertical, 11)
                        .foregroundStyle(tab == item ? .white : Color(white: 0.55))
                        .background {
                            if tab == item {
                                Capsule().fill(Color.white.opacity(0.12)).matchedGeometryEffect(id: "dock", in: dockAnimation)
                            }
                        }
                        .contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }.padding(6).background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 1))
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
    }
    @Namespace private var dockAnimation
}

private enum ForgeTab: String, CaseIterable, Identifiable {
    case home, tools, settings
    var id: String { rawValue }
    var title: String {
        switch self { case .home: return "Главная"; case .tools: return "Инструменты"; case .settings: return "Настройки" }
    }
    var icon: String {
        switch self { case .home: return "house.fill"; case .tools: return "square.grid.2x2"; case .settings: return "gearshape" }
    }
}

// Add new modules here; both the searchable tools screen and routing use this registry.
private enum ForgeFeature: String, CaseIterable, Identifiable {
    case passcode, wallpaper, customDisplay, collections, statusBar, therminal, dynamicIsland
    var id: String { rawValue }
    var title: String {
        switch self {
        case .passcode: return "Код-пароль"
        case .wallpaper: return "Обои .tendies"
        case .customDisplay: return "Custom Display"
        case .collections: return "Каталог обоев"
        case .statusBar: return "Status Bar"
        case .therminal: return "Therminal"
        case .dynamicIsland: return "Dynamic Island"
        }
    }
    var subtitle: String {
        switch self {
        case .passcode: return "Фото, клавиши и темы экрана пароля"
        case .wallpaper: return "Создание и импорт анимированных обоев"
        case .customDisplay: return "Своя ширина и высота экрана"
        case .collections: return "Сохранённые проекты и пакеты"
        case .statusBar: return "Название оператора: текст, символы и эмоджи"
        case .therminal: return "Встроенный терминал: команды и файлы"
        case .dynamicIsland: return "Отключение Dynamic Island"
        }
    }
    var icon: String {
        switch self {
        case .passcode: return "lock"
        case .wallpaper: return "photo.on.rectangle.angled"
        case .customDisplay: return "iphone"
        case .collections: return "square.grid.2x2"
        case .statusBar: return "antenna.radiowaves.left.and.right"
        case .therminal: return "terminal"
        case .dynamicIsland: return "capsule.portrait"
        }
    }
}

struct ReferenceRow: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 36).background(color.gradient, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(.white)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }.padding(.vertical, 5).contentShape(Rectangle())
    }
}


