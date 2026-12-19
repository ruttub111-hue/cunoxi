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
        "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max"
    ]
    static var detectedName: String { models[hardware] ?? hardware }
}

struct ReferenceHomeView: View {
    @ObservedObject var projects: ProjectsStore
    @AppStorage("device.display.model") private var model = ""
    @AppStorage("device.display.finish") private var finish = "Midnight"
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
            .background(Color.black)
            .navigationTitle("Tendies Maker")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $destination) { page in
                VStack(spacing: 0) {
                    HStack {
                        Button { destination = nil } label: { Label("Назад", systemImage: "chevron.left") }
                        Spacer()
                    }.padding(.horizontal, 20).padding(.vertical, 12).background(Color.black)
                    switch page {
                    case .wallpaper: ProjectsListView(store: projects)
                    case .passcode: PasscodeView()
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
                    PhoneArtwork(finish: finish, model: model.isEmpty ? DeviceIdentity.detectedName : model).frame(width: 82, height: 128)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(model.isEmpty ? DeviceIdentity.detectedName : model).font(.headline)
                        Text("iOS \(UIDevice.current.systemVersion)").foregroundStyle(.secondary)
                        Text("Цвет: \(finish)").font(.subheadline).foregroundStyle(.secondary)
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

struct PhoneArtwork: View {
    let finish: String
    var model = "iPhone 14"
    static let finishes = ["Midnight", "Starlight", "Blue", "Purple", "Pink", "Red", "Natural Titanium"]
    private var color: Color {
        switch finish {
        case "Starlight": return Color(white: 0.83)
        case "Blue": return .blue
        case "Purple": return .purple
        case "Pink": return .pink
        case "Red": return .red
        case "Natural Titanium": return Color(red: 0.58, green: 0.55, blue: 0.5)
        default: return Color(red: 0.16, green: 0.21, blue: 0.26)
        }
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 15).fill(LinearGradient(colors: [color.opacity(0.65), color, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.3), lineWidth: 1)
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.7)).frame(width: 39, height: 44)
                VStack(spacing: 4) {
                    lens.offset(x: -7)
                    if !model.contains("SE") && !model.contains("XR") { lens.offset(x: 7) }
                }
                if model.contains("Pro") { lens.offset(x: 11, y: -7) }
            }.padding(6)
            Image(systemName: "apple.logo").foregroundStyle(.white.opacity(0.3)).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.shadow(color: .black.opacity(0.7), radius: 8, y: 5)
    }
    private var lens: some View {
        Circle().fill(.black).frame(width: 16, height: 16)
            .overlay(Circle().fill(Color.blue.opacity(0.4)).frame(width: 7, height: 7))
            .overlay(Circle().stroke(.gray, lineWidth: 1))
    }
}

struct DeviceAppearanceView: View {
    @AppStorage("device.display.model") private var model = ""
    @AppStorage("device.display.finish") private var finish = "Midnight"
    var body: some View {
        Form {
            Section {
                PhoneArtwork(finish: finish, model: model.isEmpty ? DeviceIdentity.detectedName : model).frame(width: 110, height: 170).frame(maxWidth: .infinity).padding()
                Picker("Модель", selection: $model) {
                    Text("Автоматически: \(DeviceIdentity.detectedName)").tag("")
                    ForEach(Array(Set(DeviceIdentity.models.values)).sorted(), id: \.self) { Text($0).tag($0) }
                }
                Picker("Цвет", selection: $finish) {
                    ForEach(PhoneArtwork.finishes, id: \.self) { Text($0).tag($0) }
                }
            } footer: {
                Text("Модель определяется автоматически. Цвет выбери вручную. Эти настройки меняют карточку в приложении; силуэт телефона схематический.")
            }
            Section("Настоящее устройство") {
                LabeledContent("Модель", value: DeviceIdentity.detectedName)
                LabeledContent("Идентификатор", value: DeviceIdentity.hardware)
                LabeledContent("iOS", value: UIDevice.current.systemVersion)
            }
            Button("Сбросить оформление") { model = ""; finish = "Midnight" }
        }.navigationTitle("Цвет и модель").navigationBarTitleDisplayMode(.inline)
    }
}
