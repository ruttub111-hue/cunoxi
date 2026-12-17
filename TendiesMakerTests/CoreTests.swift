import XCTest
import UIKit
import CoreImage
@testable import TendiesMaker

final class CoreTests: XCTestCase {
    func testAllEightPhotoOrientationsAgreeWithCoreImage() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = false
        let source = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 30), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
            UIColor.green.setFill(); context.fill(CGRect(x: 10, y: 0, width: 10, height: 10))
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 10, width: 10, height: 20))
        }
        let cg = try XCTUnwrap(source.cgImage)
        let orientations: [(UIImage.Orientation, Int32)] = [
            (.up, 1), (.upMirrored, 2), (.down, 3), (.downMirrored, 4),
            (.leftMirrored, 5), (.right, 6), (.rightMirrored, 7), (.left, 8)
        ]
        let ciContext = CIContext()
        for (orientation, exif) in orientations {
            let image = UIImage(cgImage: cg, scale: 1, orientation: orientation)
            let normalized = image.normalizedForEditing()
            let oriented = CIImage(cgImage: cg).oriented(forExifOrientation: exif)
            let expected = try XCTUnwrap(ciContext.createCGImage(oriented, from: oriented.extent))
            XCTAssertEqual(normalized.imageOrientation, .up)
            XCTAssertEqual(normalized.cgImage?.width, expected.width, "orientation \(exif)")
            XCTAssertEqual(normalized.cgImage?.height, expected.height, "orientation \(exif)")
            let actualBytes = try pixels(XCTUnwrap(normalized.cgImage))
            let expectedBytes = try pixels(expected)
            XCTAssertEqual(actualBytes.count, expectedBytes.count)
            XCTAssertTrue(zip(actualBytes, expectedBytes).allSatisfy { abs(Int($0.0) - Int($0.1)) <= 2 }, "orientation \(exif)")
        }
    }

    func testImageStoragePreservesTransparency() throws {
        let project = WallpaperProject()
        defer { try? FileManager.default.removeItem(at: project.folderURL) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
        }
        let name = try XCTUnwrap(ImageStore.save(image, in: project))
        XCTAssertEqual(URL(fileURLWithPath: name).pathExtension, "png")
        // Decode the bytes from disk instead of returning ImageStore's memory cache.
        let disk = try XCTUnwrap(UIImage(contentsOfFile: project.folderURL.appendingPathComponent(name).path))
        let bytes = try pixels(XCTUnwrap(disk.cgImage))
        XCTAssertEqual(bytes[3], 0)
        XCTAssertEqual(bytes[(1 * 4 + 1) * 4 + 3], 255)
    }

    func testThrownPetStaysInsideBounds() {
        var pet = PetMotion(position: CGPoint(x: 100, y: 200), velocity: CGVector(dx: 1700, dy: -1700))
        let area = CGRect(x: 10, y: 40, width: 370, height: 760)
        for _ in 0..<3600 {
            pet.step(dt: 1.0 / 60, area: area, halfSize: 38, gravity: CGVector(dx: 180, dy: 900), autoJump: true)
            XCTAssertTrue(pet.position.x.isFinite && pet.position.y.isFinite)
            XCTAssertTrue((area.minX + 38...area.maxX - 38).contains(pet.position.x))
            XCTAssertTrue((area.minY + 38...area.maxY - 38).contains(pet.position.y))
        }
    }

    func testPetBouncesAndJumps() {
        let area = CGRect(x: 0, y: 0, width: 400, height: 800)
        var pet = PetMotion(position: CGPoint(x: 365, y: 400), velocity: CGVector(dx: 500, dy: 0))
        pet.step(dt: 1.0 / 60, area: area, halfSize: 38, gravity: .zero, autoJump: false)
        XCTAssertLessThan(pet.velocity.dx, 0)
        pet = PetMotion(position: CGPoint(x: 200, y: 762), velocity: .zero, jumpTime: 3)
        pet.step(dt: 1.0 / 60, area: area, halfSize: 38, gravity: CGVector(dx: 0, dy: 900), autoJump: true)
        XCTAssertLessThan(pet.velocity.dy, 0)
    }

    func testBundledGhostHasTransparentBackground() throws {
        let image = try XCTUnwrap(GhostArtwork.image, "GhostReference.jpg decoded but transparent artwork processing failed")
        let cg = try XCTUnwrap(image.cgImage)
        let bytes = try pixels(cg)
        XCTAssertEqual(bytes[3], 0)
        XCTAssertTrue(stride(from: 3, to: bytes.count, by: 4).contains { bytes[$0] > 200 })
    }

    func testGhostJPEGIsPresentAndDecodableInApplicationBundle() throws {
        let url = try XCTUnwrap(GhostArtwork.resourceURL,
            "GhostReference.jpg is missing from the application Copy Bundle Resources phase")
        XCTAssertEqual(url.pathExtension, "jpg")
        let image = try XCTUnwrap(UIImage(contentsOfFile: url.path), "Bundled JPEG cannot be decoded")
        XCTAssertEqual(image.size.width, 736)
        XCTAssertEqual(image.size.height, 736)
    }

    func testLegacyPhotoDataDecodesWithoutNewFields() throws {
        let data = PhotoLayerData(fileName: "legacy.jpg")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        object.removeValue(forKey: "mirrorHorizontal"); object.removeValue(forKey: "mirrorVertical")
        let decoded = try JSONDecoder().decode(PhotoLayerData.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(decoded.mirrorHorizontal)
        XCTAssertNil(decoded.mirrorVertical)
        XCTAssertEqual(decoded.fileName, "legacy.jpg")
    }

    func testStoredZipRoundTripAndTruncatedHeaders() {
        let zip = SimpleZip()
        let content = Data("Привет".utf8)
        zip.add(name: "project.json", data: content)
        let archive = zip.finalize()
        XCTAssertEqual(SimpleZipReader.readEntries(from: archive)["project.json"], content)
        for count in 0..<30 { XCTAssertTrue(SimpleZipReader.readEntries(from: Data(archive.prefix(count))).isEmpty) }
        var damaged = archive
        let contentOffset = 30 + "project.json".utf8.count
        damaged[contentOffset] ^= 0xFF
        XCTAssertTrue(SimpleZipReader.readEntries(from: damaged).isEmpty)
    }

    func testEditableProjectRoundTripKeepsPhotoFile() throws {
        var source = WallpaperProject()
        source.name = UUID().uuidString
        defer { try? FileManager.default.removeItem(at: source.folderURL) }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let name = try XCTUnwrap(ImageStore.save(image, in: source))
        var layer = WallpaperLayer.makeDefault(kind: .photo)
        layer.photo?.fileName = name
        source.layers = [layer]
        let exported = try XCTUnwrap(TendiesExporter.exportProjectFile(project: source))
        defer { try? FileManager.default.removeItem(at: exported.fileURL) }
        let imported = try XCTUnwrap(TendiesExporter.importProjectFile(from: exported.fileURL))
        defer { try? FileManager.default.removeItem(at: imported.folderURL) }
        XCTAssertNotEqual(source.id, imported.id)
        XCTAssertEqual(imported.layers, source.layers)
        XCTAssertEqual(try Data(contentsOf: source.folderURL.appendingPathComponent(name)),
                       try Data(contentsOf: imported.folderURL.appendingPathComponent(name)))
    }

    func testProjectImportRejectsMissingAndEscapingPhotoFiles() throws {
        for file in ["missing.png", "../outside.png"] {
            var project = WallpaperProject()
            var layer = WallpaperLayer.makeDefault(kind: .photo)
            layer.photo?.fileName = file
            project.layers = [layer]
            let zip = SimpleZip()
            zip.add(name: "project.json", data: try JSONEncoder().encode(project))
            if file.contains("..") { zip.add(name: "assets/" + file, data: Data([1, 2, 3])) }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tendmake")
            defer { try? FileManager.default.removeItem(at: url) }
            try zip.finalize().write(to: url)
            XCTAssertNil(TendiesExporter.importProjectFile(from: url))
        }
    }

    func testStateVisibilityIsIndependent() {
        var layer = WallpaperLayer.makeDefault(kind: .photo)
        layer.showOnLocked = true; layer.showOnUnlocked = false; layer.showOnAOD = false
        XCTAssertTrue(layer.isVisible(in: .locked))
        XCTAssertFalse(layer.isVisible(in: .unlocked))
        layer.isVisible = false
        XCTAssertFalse(layer.isVisible(in: .locked))
    }

    @MainActor
    func testStateExportsUseOwnWallpaperWithoutPreviewClock() async throws {
        var project = WallpaperProject()
        project.enableAOD = true
        let cases: [(PreviewState, String, Int)] = [(.locked, "#FF0000", 0), (.unlocked, "#0000FF", 2), (.aod, "#00FF00", 1)]
        for (state, color, _) in cases {
            var layer = WallpaperLayer.makeDefault(kind: .gradient)
            layer.gradient?.colorHexTop = color
            layer.gradient?.colorHexBottom = color
            layer.showOnLocked = state == .locked
            layer.showOnUnlocked = state == .unlocked
            layer.showOnAOD = state == .aod
            project.layers.append(layer)
        }
        for (state, _, dominant) in cases {
            let image = try XCTUnwrap(TendiesExporter.renderState(project: project, state: state,
                size: CGSize(width: 80, height: 174)))
            let cg = try XCTUnwrap(image.cgImage)
            let bytes = try pixels(cg)
            let reference = ((cg.height / 2) * cg.width + cg.width / 2) * 4
            XCTAssertGreaterThan(bytes[reference + dominant], 0, "State must remain visible, including AOD")
            for other in 0..<3 where other != dominant {
                XCTAssertGreaterThan(bytes[reference + dominant], bytes[reference + other])
            }
            // A solid wallpaper must remain solid where the preview clock would be.
            for y in 4..<(cg.height - 4) {
                for x in 4..<(cg.width - 4) {
                    for channel in 0..<3 {
                        let offset = (y * cg.width + x) * 4 + channel
                        XCTAssertLessThanOrEqual(abs(Int(bytes[offset]) - Int(bytes[reference + channel])), 2)
                    }
                }
            }
        }
    }

    func testPasscodePosterDescriptorIsSelfConsistent() throws {
        let pixels = CGSize(width: 1179, height: 2556)
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(jpegData: jpeg, pixelSize: pixels))
        let byPath = Dictionary(uniqueKeysWithValues: poster.files.map { ($0.path, $0.data) })
        let contents = "versions/1/contents"
        let wallpaperDir = contents + "/" + PasscodePosterBuilder.wallpaperName
        let backgroundDir = wallpaperDir + "/" + PasscodePosterBuilder.backgroundCA
        let floatingDir = wallpaperDir + "/" + PasscodePosterBuilder.floatingCA

        XCTAssertEqual(String(data: try XCTUnwrap(byPath["com.apple.posterkit.provider.descriptor.identifier"]), encoding: .utf8), String(poster.posterID))
        XCTAssertEqual(String(data: try XCTUnwrap(byPath["com.apple.posterkit.role.identifier"]), encoding: .utf8), "PRPosterRoleLockScreen")
        XCTAssertNotNil(byPath["providerInfo.plist"])
        XCTAssertEqual(byPath[backgroundDir + "/assets/0.jpg"], jpeg)

        let wallpaperData = try XCTUnwrap(byPath[wallpaperDir + "/Wallpaper.plist"])
        let wallpaper = try XCTUnwrap(try PropertyListSerialization.propertyList(from: wallpaperData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(wallpaper["identifier"] as? Int, poster.posterID)
        XCTAssertEqual(wallpaper["logicalScreenClass"] as? String, PasscodePosterBuilder.templateScreen)
        let assets = try XCTUnwrap(wallpaper["assets"] as? [String: Any])
        let lockAndHome = try XCTUnwrap(assets["lockAndHome"] as? [String: Any])
        let entry = try XCTUnwrap(lockAndHome["default"] as? [String: Any])
        XCTAssertEqual(entry["identifier"] as? Int, poster.posterID)
        XCTAssertEqual(entry["backgroundAnimationFileName"] as? String, PasscodePosterBuilder.backgroundCA)
        XCTAssertEqual(entry["floatingAnimationFileNameKey"] as? String, PasscodePosterBuilder.floatingCA)

        let infoData = try XCTUnwrap(byPath[contents + "/com.apple.posterkit.provider.contents.userInfo"])
        let info = try XCTUnwrap(try PropertyListSerialization.propertyList(from: infoData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(info["wallpaperRepresentingFileName"] as? String, PasscodePosterBuilder.wallpaperName)
        XCTAssertEqual(info["wallpaperRepresentingIdentifier"] as? Int, poster.posterID)

        let indexData = try XCTUnwrap(byPath[backgroundDir + "/index.xml"])
        let index = try XCTUnwrap(try PropertyListSerialization.propertyList(from: indexData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual((index["documentWidth"] as? NSNumber)?.intValue, 1179)
        XCTAssertEqual((index["documentHeight"] as? NSNumber)?.intValue, 2556)
        XCTAssertEqual(index["rootDocument"] as? String, "main.caml")

        let caml = try XCTUnwrap(String(data: try XCTUnwrap(byPath[backgroundDir + "/main.caml"]), encoding: .utf8))
        XCTAssertTrue(caml.contains("src=\"assets/0.jpg\""))
        XCTAssertTrue(caml.contains("bounds=\"0 0 1179 2556\""))
        XCTAssertNotNil(byPath[floatingDir + "/index.xml"])
        XCTAssertNotNil(byPath[floatingDir + "/main.caml"])

        let floatingIndexData = try XCTUnwrap(byPath[floatingDir + "/index.xml"])
        XCTAssertNoThrow(try PropertyListSerialization.propertyList(from: floatingIndexData, options: [], format: nil))
        for file in poster.files {
            XCTAssertFalse(file.path.hasPrefix("/"))
            XCTAssertFalse(file.path.contains(".."))
            XCTAssertFalse(file.data.isEmpty)
        }
    }

    func testPasscodeRendererProducesRequestedPixelSize() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
            UIColor.blue.setFill(); context.fill(CGRect(x: 200, y: 0, width: 200, height: 300))
        }
        let target = CGSize(width: 180, height: 390)
        let rendered = try XCTUnwrap(PasscodeRenderer.render(photo: source, zoom: 1, angle: 0,
                                                             offsetX: 0, offsetY: 0, targetSize: target))
        let cg = try XCTUnwrap(rendered.cgImage)
        XCTAssertEqual(cg.width, 180)
        XCTAssertEqual(cg.height, 390)
        XCTAssertNil(PasscodeRenderer.render(photo: source, zoom: 1, angle: 0, offsetX: 0, offsetY: 0,
                                             targetSize: .zero))
    }

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        XCTAssertTrue(ok)
        return bytes
    }
}
