import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import ZIPFoundation
import ImageIO
import CoreImage
import CoreImage.CIFilterBuiltins

extension UTType {
    static let tendies = UTType(exportedAs: "com.gorilla.tendies", conformingTo: .zip)
}

struct PNGAsset: Identifiable, Hashable {
    let path: String
    let width: Int
    let height: Int
    var id: String { path }
    var displayName: String { URL(fileURLWithPath: path).lastPathComponent }
}

@MainActor
final class PackageEditor: ObservableObject {
    @Published var assets: [PNGAsset] = []
    @Published var selectedPath: String?
    @Published var packageName = "Новый проект"
    @Published var status = "Добавь фото или открой .tendies"
    private(set) var packageRoot: URL?

    var selectedImage: UIImage? {
        guard let packageRoot, let selectedPath else { return nil }
        return UIImage(contentsOfFile: packageRoot.appendingPathComponent(selectedPath).path)
    }

    func openPackage(at sourceURL: URL) throws {
        let access = sourceURL.startAccessingSecurityScopedResource()
        defer { if access { sourceURL.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("TendiesStudio-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        let localArchive = work.appendingPathComponent(sourceURL.lastPathComponent)
        try fm.copyItem(at: sourceURL, to: localArchive)
        guard let archive = Archive(url: localArchive, accessMode: .read) else { throw EditorError.invalidArchive }
        let root = work.appendingPathComponent("Package", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        for entry in archive {
            guard entry.type == .file else { continue }
            let destination = root.appendingPathComponent(entry.path)
            let rootPath = root.standardizedFileURL.path + "/"
            guard destination.standardizedFileURL.path.hasPrefix(rootPath) else {
                throw EditorError.unsafeArchivePath(entry.path)
            }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            _ = try archive.extract(entry, to: destination)
        }
        var found: [PNGAsset] = []
        let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension.lowercased() == "png",
                  let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            found.append(PNGAsset(path: String(url.path.dropFirst(root.path.count + 1)), width: image.width, height: image.height))
        }
        guard !found.isEmpty else { throw EditorError.noPNGAssets }
        packageRoot = root
        assets = found.sorted { $0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending }
        selectedPath = assets.first?.path
        packageName = sourceURL.deletingPathExtension().lastPathComponent
        status = "Открыт пакет · слоёв: \(assets.count)"
    }

    func applyPhoto(_ image: UIImage, rotation: Double, scale: Double, offsetX: Double, offsetY: Double,
                    brightness: Double, contrast: Double, blur: Double) throws {
        guard let selectedPath, let packageRoot,
              let asset = assets.first(where: { $0.path == selectedPath }) else { throw EditorError.noSelection }
        guard let source = image.cgImage else { throw EditorError.invalidImage }
        let oriented = UIImage(cgImage: source, scale: 1, orientation: image.imageOrientation)
        let target = CGSize(width: asset.width, height: asset.height)
        let ciContext = CIContext()
        var ci = CIImage(image: oriented) ?? CIImage(cgImage: source)
        let color = CIFilter.colorControls()
        color.inputImage = ci
        color.brightness = Float(brightness)
        color.contrast = Float(contrast)
        ci = color.outputImage ?? ci
        if blur > 0.01 {
            let filter = CIFilter.gaussianBlur()
            filter.inputImage = ci
            filter.radius = Float(blur)
            ci = filter.outputImage ?? ci
        }
        let extent = ci.extent
        if let cg = ciContext.createCGImage(ci, from: extent) {
            let filtered = UIImage(cgImage: cg)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            let renderer = UIGraphicsImageRenderer(size: target, format: format)
            let rendered = renderer.image { ctx in
                UIColor.clear.setFill()
                ctx.fill(CGRect(origin: .zero, size: target))
                let fit = max(target.width / filtered.size.width, target.height / filtered.size.height)
                let fitted = CGSize(width: filtered.size.width * fit, height: filtered.size.height * fit)
                ctx.cgContext.translateBy(x: target.width / 2 + offsetX, y: target.height / 2 + offsetY)
                ctx.cgContext.rotate(by: rotation * .pi / 180)
                ctx.cgContext.scaleBy(x: scale, y: scale)
                filtered.draw(in: CGRect(x: -fitted.width / 2, y: -fitted.height / 2, width: fitted.width, height: fitted.height))
            }
            guard let png = rendered.pngData() else { throw EditorError.pngEncodingFailed }
            try png.write(to: packageRoot.appendingPathComponent(selectedPath), options: .atomic)
            status = "Изменения применены к слою"
        } else {
            throw EditorError.invalidImage
        }
    }

    func makeExportDocument() throws -> TendiesDocument {
        guard let packageRoot else { throw EditorError.noPackage }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName(packageName))-\(UUID().uuidString).tendies")
        guard let archive = Archive(url: output, accessMode: .create) else { throw EditorError.cannotCreateArchive }
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: packageRoot, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else { throw EditorError.noPackage }
        for case let file as URL in enumerator {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let relative = String(file.path.dropFirst(packageRoot.path.count + 1))
            try archive.addEntry(with: relative, fileURL: file)
        }
        return TendiesDocument(data: try Data(contentsOf: output))
    }

    private func safeName(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return cleaned.isEmpty ? "Wallpaper" : cleaned
    }
}

enum EditorError: LocalizedError {
    case invalidArchive, noPNGAssets, noSelection, invalidImage, pngEncodingFailed, noPackage, cannotCreateArchive, unsafeArchivePath(String)
    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "Не удалось прочитать ZIP/.tendies-пакет."
        case .noPNGAssets: return "В пакете не найдены PNG-слои."
        case .noSelection: return "Сначала открой .tendies и выбери слой."
        case .invalidImage: return "Не удалось прочитать изображение."
        case .pngEncodingFailed: return "Не удалось сохранить PNG."
        case .noPackage: return "Сначала открой существующий .tendies-пакет."
        case .cannotCreateArchive: return "Не удалось создать архив."
        case .unsafeArchivePath(let path): return "Небезопасный путь в архиве: \(path)"
        }
    }
}

struct TendiesDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.tendies, .zip, .data] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct ContentView: View {
    @StateObject private var editor = PackageEditor()
    @State private var showingImporter = false
    @State private var showingExporter = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var exportDocument = TendiesDocument()
    @State private var photo: UIImage?
    @State private var alertMessage: String?
    @State private var busy = false
    @State private var rotation = 0.0
    @State private var scale = 1.0
    @State private var offsetX = 0.0
    @State private var offsetY = 0.0
    @State private var brightness = 0.0
    @State private var contrast = 1.0
    @State private var blur = 0.0
    @State private var showLockScreen = true
    @State private var showAOD = false
    @State private var previewTab = 0

    private var baseImage: UIImage? { photo ?? editor.selectedImage }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.025, green: 0.035, blue: 0.075), Color(red: 0.08, green: 0.055, blue: 0.15), Color(red: 0.025, green: 0.045, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    topBar
                    previewCard
                    photoActions
                    transformCard
                    appearanceCard
                    layersCard
                    exportButton
                    Text(editor.status).font(.caption2).foregroundStyle(.white.opacity(0.48)).padding(.bottom, 24)
                }
                .padding(.horizontal, 17)
                .padding(.top, 10)
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.tendies, .zip, .data], allowsMultipleSelection: false) { result in
            do {
                if let url = try result.get().first { try editor.openPackage(at: url); photo = nil }
            } catch { alertMessage = error.localizedDescription }
        }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task {
                busy = true
                defer { busy = false; selectedPhoto = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw EditorError.invalidImage }
                    photo = image
                } catch { alertMessage = error.localizedDescription }
            }
        }
        .fileExporter(isPresented: $showingExporter, document: exportDocument, contentType: .tendies, defaultFilename: "\(editor.packageName)-edited.tendies") { result in
            switch result {
            case .success: editor.status = "Экспорт завершён"
            case .failure(let error): alertMessage = error.localizedDescription
            }
        }
        .alert("Tendies Studio", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("Понятно", role: .cancel) { alertMessage = nil }
        } message: { Text(alertMessage ?? "") }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial).overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.16), lineWidth: 1))
                Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: 21, weight: .semibold)).foregroundStyle(LinearGradient(colors: [.cyan, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
            }.frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text("TENDIES STUDIO").font(.system(size: 17, weight: .black, design: .rounded)).tracking(1.3).foregroundStyle(.white)
                Text("LIQUID WALLPAPER LAB").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(2.0).foregroundStyle(.cyan.opacity(0.75))
            }
            Spacer()
            Button { showingImporter = true } label: {
                Image(systemName: "folder.badge.plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).frame(width: 42, height: 42).background(.ultraThinMaterial, in: Circle()).overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 1))
            }
        }
        .padding(.bottom, 2)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ПРЕДПРОСМОТР").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.7).foregroundStyle(.white.opacity(0.55))
                    Text(showAOD ? "Always-On Display" : "Экран iPhone").font(.system(size: 18, weight: .bold, design: .rounded))
                }
                Spacer()
                HStack(spacing: 4) {
                    previewPill("Экран", selected: !showAOD) { showAOD = false }
                    previewPill("AOD", selected: showAOD) { showAOD = true }
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 34).fill(Color.black).overlay(RoundedRectangle(cornerRadius: 34).stroke(.white.opacity(0.3), lineWidth: 1.2))
                VStack(spacing: 0) {
                    ZStack {
                        if let image = baseImage {
                            Image(uiImage: image).resizable().scaledToFill()
                                .brightness(brightness).contrast(contrast).blur(radius: blur)
                                .rotationEffect(.degrees(rotation)).scaleEffect(scale).offset(x: offsetX * 0.16, y: offsetY * 0.16)
                        } else {
                            LinearGradient(colors: [Color(red: 0.08, green: 0.18, blue: 0.32), Color(red: 0.28, green: 0.12, blue: 0.38), Color(red: 0.04, green: 0.08, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            Circle().fill(.cyan.opacity(0.3)).frame(width: 160).blur(radius: 42).offset(x: 48, y: -80)
                            Text("YOUR WALLPAPER").font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    .overlay(alignment: .top) {
                        if showLockScreen && !showAOD {
                            VStack(spacing: 2) {
                                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 11, weight: .medium)).textCase(.uppercase)
                                Text(Date.now, format: .dateTime.hour().minute()).font(.system(size: 54, weight: .light, design: .rounded)).tracking(-2)
                            }.foregroundStyle(.white.opacity(0.95)).shadow(color: .black.opacity(0.3), radius: 8).padding(.top, 42)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if showLockScreen && !showAOD {
                            HStack {
                                Image(systemName: "flashlight.off.fill").font(.system(size: 13)).frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle())
                                Spacer()
                                Image(systemName: "camera.fill").font(.system(size: 13)).frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle())
                            }.foregroundStyle(.white).padding(.horizontal, 20).padding(.bottom, 17)
                        }
                    }
                    .overlay { if showAOD { Color.black.opacity(0.74) } }
                }
                .clipShape(RoundedRectangle(cornerRadius: 28)).padding(6)
                VStack {
                    Capsule().fill(.black).frame(width: 78, height: 21).padding(.top, 9)
                    Spacer()
                }
                if showAOD {
                    VStack(spacing: 4) {
                        Text(Date.now, format: .dateTime.hour().minute()).font(.system(size: 44, weight: .light, design: .rounded)).foregroundStyle(.white.opacity(0.78))
                        Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                    }.shadow(color: .black, radius: 8)
                }
            }
            .frame(width: 218, height: 400).frame(maxWidth: .infinity)
            HStack(spacing: 7) {
                Circle().fill(showAOD ? .green : .cyan).frame(width: 6, height: 6)
                Text(showAOD ? "AOD · затемнённый режим предпросмотра" : "LIVE PREVIEW · макет экрана блокировки").font(.system(size: 9, weight: .semibold, design: .rounded)).tracking(0.5).foregroundStyle(.white.opacity(0.58))
            }.frame(maxWidth: .infinity)
        }
        .glassPanel()
    }

    private func previewPill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(selected ? .black : .white.opacity(0.7)).padding(.horizontal, 11).padding(.vertical, 7).background(selected ? Color.cyan : Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var photoActions: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                Label("Добавить фото", systemImage: "photo.badge.plus").frame(maxWidth: .infinity).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.black).padding(.vertical, 14).background(LinearGradient(colors: [.cyan, Color(red: 0.48, green: 0.82, blue: 1)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 16))
            }.disabled(busy)
            Button { showingImporter = true } label: {
                Label("Открыть", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white).padding(.vertical, 14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.14), lineWidth: 1))
            }
        }
    }

    private var transformCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionHeading("Настройка фото", subtitle: "Положение, размер и поворот")
            sliderRow("Поворот", value: $rotation, range: -180...180, suffix: "°", icon: "rotate.right")
            sliderRow("Масштаб", value: $scale, range: 0.4...2.5, suffix: "×", icon: "arrow.up.left.and.arrow.down.right")
            sliderRow("По горизонтали", value: $offsetX, range: -150...150, suffix: " px", icon: "arrow.left.and.right")
            sliderRow("По вертикали", value: $offsetY, range: -150...150, suffix: " px", icon: "arrow.up.and.down")
            HStack(spacing: 9) {
                Button { rotation = max(-180, rotation - 90) } label: { Label("−90°", systemImage: "rotate.left").frame(maxWidth: .infinity) }
                Button { rotation = 0; scale = 1; offsetX = 0; offsetY = 0 } label: { Label("Сброс", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                Button { rotation = min(180, rotation + 90) } label: { Label("+90°", systemImage: "rotate.right").frame(maxWidth: .infinity) }
            }.font(.system(size: 11, weight: .semibold, design: .rounded)).buttonStyle(GlassSmallButton())
        }.glassPanel()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionHeading("Внешний вид", subtitle: "Тонкая настройка изображения и экрана")
            sliderRow("Яркость", value: $brightness, range: -0.5...0.5, suffix: "", icon: "sun.max")
            sliderRow("Контраст", value: $contrast, range: 0.5...1.8, suffix: "×", icon: "circle.lefthalf.filled")
            sliderRow("Размытие", value: $blur, range: 0...18, suffix: " px", icon: "drop.halffull")
            Divider().overlay(.white.opacity(0.1))
            toggleRow("Показывать на экране блокировки", detail: "Часы и элементы блокировки в макете", icon: "lock.fill", isOn: $showLockScreen)
            toggleRow("Always-On Display", detail: "Затемнённый режим предпросмотра", icon: "sun.max.fill", isOn: $showAOD)
        }.glassPanel()
    }

    private var layersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Слои проекта", subtitle: editor.assets.isEmpty ? "Открой существующий .tendies-пакет" : "Выбери слой, в который применить фото")
            if editor.assets.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up").font(.title2).foregroundStyle(.cyan)
                    Text("Сначала открой .tendies-шаблон. Фото можно будет применить к выбранному PNG-слою.").font(.caption).foregroundStyle(.white.opacity(0.62))
                }.padding(12).background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(editor.assets) { asset in
                    Button { editor.selectedPath = asset.path } label: {
                        HStack(spacing: 10) {
                            Image(systemName: asset.path.localizedCaseInsensitiveContains("particle") ? "sparkles" : "photo").foregroundStyle(.cyan).frame(width: 25)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(asset.displayName).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(.white)
                                Text("\(asset.width) × \(asset.height) px").font(.system(size: 10, design: .rounded)).foregroundStyle(.white.opacity(0.45))
                            }
                            Spacer()
                            if editor.selectedPath == asset.path { Image(systemName: "checkmark.circle.fill").foregroundStyle(.cyan) }
                        }.padding(10).background(editor.selectedPath == asset.path ? .cyan.opacity(0.12) : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }
            if photo != nil {
                Button {
                    do {
                        try editor.applyPhoto(photo!, rotation: rotation, scale: scale, offsetX: offsetX, offsetY: offsetY, brightness: brightness, contrast: contrast, blur: blur)
                        photo = nil
                    } catch { alertMessage = error.localizedDescription }
                } label: {
                    Label("Применить настройки к выбранному слою", systemImage: "checkmark.circle.fill").font(.system(size: 12, weight: .bold, design: .rounded)).frame(maxWidth: .infinity).padding(.vertical, 13).foregroundStyle(.black).background(.cyan, in: RoundedRectangle(cornerRadius: 14))
                }.disabled(editor.selectedPath == nil)
            }
        }.glassPanel()
    }

    private var exportButton: some View {
        Button {
            do { exportDocument = try editor.makeExportDocument(); showingExporter = true }
            catch { alertMessage = error.localizedDescription }
        } label: {
            HStack {
                Image(systemName: "square.and.arrow.up.fill")
                Text("Экспортировать .tendies")
                Spacer()
                Image(systemName: "arrow.up.right")
            }.font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white).padding(17).background(LinearGradient(colors: [Color(red: 0.35, green: 0.25, blue: 0.85), Color(red: 0.12, green: 0.55, blue: 0.82)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.2), lineWidth: 1))
        }.disabled(editor.assets.isEmpty)
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(subtitle).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.48))
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, suffix: String, icon: String) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.cyan).frame(width: 18)
                Text(title).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.82))
                Spacer()
                Text("\(value.wrappedValue, specifier: "%.1f")\(suffix)").font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.cyan)
            }
            Slider(value: value, in: range).tint(.cyan)
        }
    }

    private func toggleRow(_ title: String, detail: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(.cyan).frame(width: 30, height: 30).background(.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                Text(detail).font(.system(size: 9, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.42))
            }
            Spacer()
            Toggle(title, isOn: isOn).labelsHidden().tint(.cyan).scaleEffect(0.88, anchor: .trailing)
        }
    }
}

struct GlassPanel: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(16).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23)).background(RoundedRectangle(cornerRadius: 23).fill(.white.opacity(0.035))).overlay(RoundedRectangle(cornerRadius: 23).stroke(LinearGradient(colors: [.white.opacity(0.23), .white.opacity(0.045)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
    }
}

extension View { func glassPanel() -> some View { modifier(GlassPanel()) } }

struct GlassSmallButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 8).padding(.vertical, 10).foregroundStyle(.white.opacity(configuration.isPressed ? 0.55 : 0.85)).background(.white.opacity(configuration.isPressed ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 11)).overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.1), lineWidth: 1))
    }
}
