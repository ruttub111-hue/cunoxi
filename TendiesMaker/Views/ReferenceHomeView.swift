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
    @AppStorage("device.display.model") private var model = ""
    @AppStorage("device.photo.revision") private var portraitRevision = 0
    @State private var destination: Destination?
    enum Destination: String, Identifiable {
        case wallpaper, passcode, settings, collections
        var id: String { rawValue }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    deviceCard
                    PanelSection(title: "Код-пароль") {
                        Button { destination = .passcode } label: {
                            ReferenceRow(title: "Темы экрана пароля", subtitle: "Фото, кружки и свой стиль клавиш", icon: "circle.grid.3x3.fill", color: .cyan)
                        }
                    }
                    PanelSection(title: "Обои") {
                        Button { destination = .wallpaper } label: {
                            ReferenceRow(title: "Кастомные обои", subtitle: "Создавай и редактируй свои обои", icon: "photo.on.rectangle.angled", color: .purple)
                        }
                        Divider()
                        Button { destination = .collections } label: {
                            ReferenceRow(title: "Моя коллекция", subtitle: "Сохранённые наборы .tendies", icon: "square.stack.3d.up.fill", color: .orange)
                        }
                    }
                    Button { destination = .settings } label: {
                        LiquidGlassCard { ReferenceRow(title: "Настройки", subtitle: "Оформление, импорт и питомцы", icon: "gearshape.fill", color: .gray) }
                    }
                    Text("Tendies Maker").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }.padding(16).padding(.bottom, 24)
            }
            .background {
                ZStack(alignment: .topTrailing) {
                    Color.black
                    RadialGradient(colors: [.cyan.opacity(0.13), .clear], center: .topTrailing, startRadius: 0, endRadius: 330)
                }.ignoresSafeArea()
            }
            .navigationTitle("Tendies Maker")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $destination) { page in
                VStack(spacing: 0) {
                    if page != .passcode {
                        HStack {
                            Button { destination = nil } label: { Label("Назад", systemImage: "chevron.left") }
                            Spacer()
                        }.padding(.horizontal, 20).padding(.vertical, 12).background(Color.black)
                    }
                    switch page {
                    case .wallpaper: ProjectsListView(store: projects)
                    case .passcode: PasscodeView(onClose: { destination = nil })
                    case .settings: SettingsView(store: projects)
                    case .collections: CollectionsView()
                    }
                }.presentationDragIndicator(.visible)
            }
        }
    }
    private var deviceCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 18) {
                    DevicePortrait(model: model.isEmpty ? DeviceIdentity.detectedName : model).frame(width: 112, height: 146)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(model.isEmpty ? DeviceIdentity.detectedName : model).font(.headline)
                        Text("iOS \(UIDevice.current.systemVersion)").foregroundStyle(.secondary)
                        Text("Цвет: \(DevicePortraitStore.finish(for: model.isEmpty ? DeviceIdentity.detectedName : model))").font(.subheadline).foregroundStyle(.secondary).id(portraitRevision)
                        Text(model.isEmpty ? "\(DeviceIdentity.hardware) · устройство" : "Модель для оформления")
                            .font(.caption2).foregroundStyle(.cyan).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                Divider()
                NavigationLink { DeviceAppearanceView() } label: {
                    HStack { Text("Сменить цвет и модель").font(.subheadline.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                }.foregroundStyle(.white)
            }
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

