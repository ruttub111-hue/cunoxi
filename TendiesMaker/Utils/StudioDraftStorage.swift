import Foundation
import UIKit

enum StudioDraftStorage {
    private struct Layer: Codable {
        let id: UUID
        let digit: String?
        let transform: StudioTransform
        let hidden: Bool
        let usesCell: Bool
    }
    private struct Document: Codable {
        let layers: [Layer]
        let mode: StudioMode
        let selected: UUID?
        let stretched: Bool
        let unclip: Bool
    }
    private static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("PasscodeStudio", isDirectory: true)
    }
    static func save(_ snapshot: StudioSnapshot) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var records: [Layer] = []
        for layer in snapshot.layers {
            let file = folder.appendingPathComponent(layer.id.uuidString + ".png")
            if !fm.fileExists(atPath: file.path) {
                guard let data = layer.image.pngData() else { throw MediaError.encoding }
                try data.write(to: file, options: .atomic)
            }
            records.append(Layer(id: layer.id, digit: layer.digit, transform: layer.transform, hidden: layer.hidden, usesCell: layer.usesCell))
        }
        let document = Document(layers: records, mode: snapshot.mode, selected: snapshot.selected, stretched: snapshot.stretched, unclip: snapshot.unclip)
        try JSONEncoder().encode(document).write(to: folder.appendingPathComponent("document.json"), options: .atomic)
        // Retain source files for undo/redo snapshots. No original photo is deleted here.
    }
    static func load() throws -> StudioSnapshot? {
        let file = folder.appendingPathComponent("document.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: file))
        guard document.layers.count <= 100 else { throw MediaError.encoding }
        var snapshot = StudioSnapshot()
        snapshot.mode = document.mode; snapshot.selected = document.selected; snapshot.stretched = document.stretched; snapshot.unclip = document.unclip
        for record in document.layers {
            guard record.digit == nil || PasscodeKeypadLayout.keyOrder.contains(record.digit!),
                  let image = UIImage(contentsOfFile: folder.appendingPathComponent(record.id.uuidString + ".png").path) else { throw MediaError.encoding }
            var layer = StudioImage(image: image, digit: record.digit, id: record.id)
            layer.transform = record.transform; layer.hidden = record.hidden; layer.usesCell = record.usesCell
            snapshot.layers.append(layer)
        }
        return snapshot
    }
}
