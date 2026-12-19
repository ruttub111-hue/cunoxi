import SwiftUI
import UIKit
import ImageIO

struct DevicePhoto: Decodable, Identifiable {
    let model: String
    let file: String
    let finish: String
    var id: String { model }
    static let all: [DevicePhoto] = {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "Devices"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([DevicePhoto].self, from: data) else { return [] }
        let order = ["iPhone XS", "iPhone XS Max", "iPhone XR", "iPhone 11 Pro", "iPhone 12", "iPhone 12 Pro",
                     "iPhone 13", "iPhone 13 Pro", "iPhone 14", "iPhone 14 Pro", "iPhone 15", "iPhone 15 Pro", "iPhone 16", "iPhone 16 Pro", "iPhone 17", "iPhone 17 Pro"]
        return entries.sorted { (order.firstIndex(of: $0.model) ?? 100) < (order.firstIndex(of: $1.model) ?? 100) }
    }()
    static func photo(for model: String) -> DevicePhoto? {
        if let exact = all.first(where: { $0.model == model }) { return exact }
        // A family image is explicitly labelled in the view, never passed off as an exact model.
        let family = model.replacingOccurrences(of: " Pro Max", with: " Pro")
            .replacingOccurrences(of: " Plus", with: "").replacingOccurrences(of: " mini", with: "")
        return all.first { $0.model == family }
    }
    private static let imageCache = NSCache<NSString, UIImage>()
    var image: UIImage? {
        if let image = Self.imageCache.object(forKey: file as NSString) { return image }
        guard let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Devices") else { return nil }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 600, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: thumbnail)
        Self.imageCache.totalCostLimit = 32 * 1024 * 1024
        Self.imageCache.setObject(image, forKey: file as NSString, cost: thumbnail.width * thumbnail.height * 4)
        return image
    }
}

enum DevicePortraitStore {
    private static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("DevicePortraits", isDirectory: true)
    }
    private static func key(_ model: String) -> String { "device.photo." + model }
    static func image(for model: String) -> UIImage? {
        if let file = UserDefaults.standard.string(forKey: key(model)), !file.contains("/"), !file.contains(".."),
           let image = UIImage(contentsOfFile: directory.appendingPathComponent(file).path) { return image }
        return DevicePhoto.photo(for: model)?.image
    }
    static func isCustom(_ model: String) -> Bool { UserDefaults.standard.string(forKey: key(model)) != nil }
    static func finish(for model: String) -> String {
        UserDefaults.standard.string(forKey: "device.finish." + model) ?? DevicePhoto.photo(for: model)?.finish ?? "Не выбран"
    }
    static func setFinish(_ finish: String, for model: String) { UserDefaults.standard.set(finish, forKey: "device.finish." + model) }
    static func save(_ image: UIImage, for model: String) throws {
        guard let data = image.pngData() else { throw MediaError.encoding }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = UUID().uuidString + ".png"
        try data.write(to: directory.appendingPathComponent(file), options: .atomic)
        let previous = UserDefaults.standard.string(forKey: key(model))
        UserDefaults.standard.set(file, forKey: key(model))
        if let previous, !previous.contains("/"), !previous.contains("..") {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(previous))
        }
    }
    static func reset(_ model: String) {
        if let file = UserDefaults.standard.string(forKey: key(model)), !file.contains("/"), !file.contains("..") {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(file))
        }
        UserDefaults.standard.removeObject(forKey: key(model))
        UserDefaults.standard.removeObject(forKey: "device.finish." + model)
    }
}

struct DevicePortrait: View {
    let model: String
    @AppStorage("device.photo.revision") private var revision = 0
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Color.clear
                if let image = DevicePortraitStore.image(for: model) {
                    Image(uiImage: image).resizable().scaledToFit().padding(5)
                } else {
                    Text("Выбери фото модели").font(.caption).foregroundStyle(.gray).multilineTextAlignment(.center).padding(10)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 16))
            if !DevicePortraitStore.isCustom(model), let photo = DevicePhoto.photo(for: model), photo.model != model {
                Text("Фото \(photo.model)").font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }.id(revision).accessibilityLabel("Фотография \(model)")
    }
}

struct DeviceAppearanceView: View {
    @AppStorage("device.display.model") private var model = ""
    @AppStorage("device.photo.revision") private var revision = 0
    @State private var picker = false
    @State private var colorName = ""
    @State private var error: String?
    private var displayed: String { model.isEmpty ? DeviceIdentity.detectedName : model }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                LiquidGlassCard {
                    VStack(spacing: 14) {
                        DevicePortrait(model: displayed).frame(height: 230)
                        Text(displayed).font(.title2.bold())
                        Text("iOS \(UIDevice.current.systemVersion)").font(.subheadline).foregroundStyle(.secondary)
                        Button("Определить мою модель", systemImage: "iphone") { model = "" }
                    }.frame(maxWidth: .infinity)
                }
                Text("Выбери модель").font(.headline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(DevicePhoto.all) { item in
                        Button { model = item.model } label: {
                            VStack(spacing: 10) {
                                DevicePortrait(model: item.model).frame(height: 135)
                                HStack {
                                    Text(item.model).font(.caption.weight(.semibold)).foregroundStyle(.white)
                                    Spacer(minLength: 0)
                                    if displayed == item.model { Image(systemName: "checkmark.circle.fill").foregroundStyle(.cyan) }
                                }
                            }.padding(10).background(Color(white: 0.1), in: RoundedRectangle(cornerRadius: 22))
                                .overlay(RoundedRectangle(cornerRadius: 22).stroke(displayed == item.model ? Color.cyan : .white.opacity(0.07), lineWidth: 1.5))
                        }.buttonStyle(.plain)
                    }
                }
                PanelSection(title: "Цвет и фотография") {
                    Text("Для каждого цвета используется настоящая фотография. Добавь фото своего цвета, если его нет среди приложенных изображений.")
                        .font(.caption).foregroundStyle(.secondary)
                    TextField("Название цвета", text: $colorName).textFieldStyle(.roundedBorder)
                        .onChange(of: colorName) { _, value in
                            DevicePortraitStore.setFinish(value, for: displayed); revision += 1
                        }
                    Button("Добавить фото другого цвета", systemImage: "photo.badge.plus") { picker = true }
                    Button("Вернуть исходное фото", role: .destructive) {
                        DevicePortraitStore.reset(displayed); colorName = DevicePortraitStore.finish(for: displayed); revision += 1
                    }
                    Text("Название цвета — подпись. Корпус на фото не перекрашивается автоматически.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Настоящее устройство: \(DeviceIdentity.detectedName) · \(DeviceIdentity.hardware)")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(16)
        }.background(Color.black).navigationTitle("Модель и цвет").navigationBarTitleDisplayMode(.inline)
            .onAppear { colorName = DevicePortraitStore.finish(for: displayed) }
            .onChange(of: model) { _, _ in colorName = DevicePortraitStore.finish(for: displayed) }
            .sheet(isPresented: $picker) {
                PhotoPicker(onFailure: { error = $0 }) { image in
                    do { try DevicePortraitStore.save(image, for: displayed); revision += 1 }
                    catch { self.error = error.localizedDescription }
                }
            }
            .alert("Фотография", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("ОК") { error = nil }
            } message: { Text(error ?? "") }
    }
}
