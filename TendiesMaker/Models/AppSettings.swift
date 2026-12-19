import SwiftUI

final class AppSettings: ObservableObject {
    @Published var accentHex: String { didSet { defaults.set(accentHex, forKey: "accentHex") } }
    @Published var petEnabled: Bool { didSet { defaults.set(petEnabled, forKey: "petEnabled") } }
    @Published var petGravity: Bool { didSet { defaults.set(petGravity, forKey: "petGravity") } }
    @Published var petSize: Double { didSet { defaults.set(petSize, forKey: "petSize") } }
    @Published var backgroundName: String { didSet { defaults.set(backgroundName, forKey: "backgroundName") } }
    @Published var backgroundIsVideo: Bool { didSet { defaults.set(backgroundIsVideo, forKey: "backgroundIsVideo") } }
    @Published var drawing: BrushLayerData { didSet { defaults.set(try? JSONEncoder().encode(drawing), forKey: "menuDrawing") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        accentHex = defaults.string(forKey: "accentHex") ?? "#0A84FF"
        petEnabled = defaults.bool(forKey: "petEnabled")
        petGravity = defaults.object(forKey: "petGravity") as? Bool ?? true
        petSize = defaults.object(forKey: "petSize") as? Double ?? 76
        backgroundName = defaults.string(forKey: "backgroundName") ?? ""
        backgroundIsVideo = defaults.bool(forKey: "backgroundIsVideo")
        if let data = defaults.data(forKey: "menuDrawing"),
           let decoded = try? JSONDecoder().decode(BrushLayerData.self, from: data) {
            drawing = decoded
        } else { drawing = BrushLayerData() }
    }

    var accent: Color { Color(hex: accentHex) }
    static var mediaDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Appearance", isDirectory: true)
    }
    var backgroundURL: URL? {
        guard !backgroundName.isEmpty else { return nil }
        return Self.mediaDirectory.appendingPathComponent(backgroundName)
    }
}
