import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation

enum MediaError: LocalizedError {
    case encoding, noVideo, saveFailed
    var errorDescription: String? {
        switch self {
        case .encoding: return "Не удалось подготовить изображение."
        case .noVideo: return "Не удалось прочитать видео. Если оно в iCloud, сначала загрузи его в Фото."
        case .saveFailed: return "Не удалось сохранить файл. Проверь свободное место."
        }
    }
}

struct VideoPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPick: (Result<URL, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .videos; config.selectionLimit = 1
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: VideoPicker
        init(_ parent: VideoPicker) { self.parent = parent }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            guard let provider = results.first?.itemProvider else { return }
            provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                let result: Result<URL, Error>
                do {
                    guard let url else { throw error ?? MediaError.noVideo }
                    let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                        .appendingPathExtension(url.pathExtension.isEmpty ? "mov" : url.pathExtension)
                    try FileManager.default.copyItem(at: url, to: copy)
                    result = .success(copy)
                } catch { result = .failure(error) }
                DispatchQueue.main.async { self.parent.onPick(result) }
            }
        }
    }
}

enum MenuMedia {
    static func saveVideo(from url: URL) async throws -> String {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite, duration.seconds > 0,
              let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else { throw MediaError.noVideo }
        try FileManager.default.createDirectory(at: AppSettings.mediaDirectory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".mov"
        let destination = AppSettings.mediaDirectory.appendingPathComponent(name)
        session.outputURL = destination
        session.outputFileType = .mov
        session.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: min(6, duration.seconds), preferredTimescale: 600))
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: destination)
            throw session.error ?? MediaError.noVideo
        }
        return name
    }
}
