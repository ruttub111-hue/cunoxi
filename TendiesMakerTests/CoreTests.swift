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

    func testPasscodeCodeHashingAndValidation() {
        XCTAssertTrue(PasscodeCode.isValid("1234", length: 4))
        XCTAssertTrue(PasscodeCode.isValid("012345", length: 6))
        XCTAssertFalse(PasscodeCode.isValid("12345", length: 4))
        XCTAssertFalse(PasscodeCode.isValid("123456", length: 4))
        XCTAssertFalse(PasscodeCode.isValid("12a4", length: 4))
        XCTAssertFalse(PasscodeCode.isValid("١٢٣٤", length: 4))
        XCTAssertFalse(PasscodeCode.isValid("", length: 4))
        XCTAssertEqual(PasscodeCode.limited("12-34 567", length: 4), "1234")
        XCTAssertEqual(PasscodeCode.limited("123456", length: 6), "123456")

        let salt = "salt"
        let hash = PasscodeCode.hash(code: "1234", salt: salt, length: 4)
        XCTAssertEqual(hash.count, 64)
        XCTAssertNotEqual(hash, "1234")
        XCTAssertNotEqual(hash, PasscodeCode.hash(code: "1234", salt: "other", length: 4))
        XCTAssertNotEqual(hash, PasscodeCode.hash(code: "1234", salt: salt, length: 6))
        XCTAssertTrue(PasscodeCode.verify(code: "1234", salt: salt, expectedHash: hash, length: 4))
        XCTAssertFalse(PasscodeCode.verify(code: "1235", salt: salt, expectedHash: hash, length: 4))
        XCTAssertFalse(PasscodeCode.verify(code: "1234", salt: salt, expectedHash: hash, length: 6))
    }

    func testPasscodeLockStoreSavesVerifiesAndDisables() throws {
        let suite = "PasscodeLockStoreTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("passcode-tests-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = PasscodeLockStore(defaults: defaults, directory: directory)
        XCTAssertFalse(store.isEnabled)
        XCTAssertEqual(store.codeLength, 6)
        XCTAssertFalse(store.verify("123456"))
        XCTAssertFalse(store.setCode("12ab", length: 4))
        XCTAssertFalse(store.isEnabled)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let background = UIGraphicsImageRenderer(size: CGSize(width: 90, height: 195), format: format).image { context in
            UIColor.purple.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 90, height: 195))
        }
        XCTAssertTrue(store.apply(code: "482915", length: 6, renderedBackground: background))
        XCTAssertTrue(store.isEnabled)
        XCTAssertEqual(store.codeLength, 6)
        XCTAssertTrue(store.verify("482915"))
        XCTAssertFalse(store.verify("482916"))
        XCTAssertFalse(store.verify("48291"))
        XCTAssertNotNil(store.loadBackground())
        XCTAssertNotEqual(defaults.string(forKey: "passcode.hash"), "482915")
        XCTAssertNil(defaults.string(forKey: "passcode.code"))

        let reopened = PasscodeLockStore(defaults: defaults, directory: directory)
        XCTAssertTrue(reopened.isEnabled)
        XCTAssertTrue(reopened.verify("482915"))
        XCTAssertNotNil(reopened.loadBackground())

        reopened.disable()
        XCTAssertFalse(reopened.isEnabled)
        XCTAssertFalse(reopened.verify("482915"))
        XCTAssertNil(reopened.loadBackground())
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.backgroundURL.path))
        XCTAssertFalse(PasscodeLockStore(defaults: defaults, directory: directory).isEnabled)
    }

    func testPasscodeLockControllerLocksUnlocksAndRequiresCodeToDisable() throws {
        let suite = "PasscodeLockControllerTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("passcode-controller-tests-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = PasscodeLockStore(defaults: defaults, directory: directory)
        XCTAssertTrue(store.setCode("2468", length: 4))
        let controller = PasscodeLockController(store: store)
        XCTAssertTrue(controller.enabled)
        XCTAssertTrue(controller.locked)
        XCTAssertEqual(controller.codeLength, 4)
        XCTAssertTrue(controller.verify("2468"))
        XCTAssertFalse(controller.verify("2469"))

        XCTAssertFalse(controller.disable(currentCode: "0000"))
        XCTAssertTrue(controller.enabled)
        XCTAssertTrue(controller.locked)

        controller.unlock()
        XCTAssertFalse(controller.locked)
        controller.lockWhenBackgrounded()
        XCTAssertTrue(controller.locked)
        controller.lockNow()
        XCTAssertTrue(controller.locked)

        XCTAssertTrue(controller.disable(currentCode: "2468"))
        XCTAssertFalse(controller.enabled)
        XCTAssertFalse(controller.locked)
        controller.lockWhenBackgrounded()
        XCTAssertFalse(controller.locked)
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
