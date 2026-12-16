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
        let image = try XCTUnwrap(GhostArtwork.image)
        let cg = try XCTUnwrap(image.cgImage)
        let bytes = try pixels(cg)
        XCTAssertEqual(bytes[3], 0)
        XCTAssertTrue(stride(from: 3, to: bytes.count, by: 4).contains { bytes[$0] > 200 })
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

    func testStateVisibilityIsIndependent() {
        var layer = WallpaperLayer.makeDefault(kind: .photo)
        layer.showOnLocked = true; layer.showOnUnlocked = false; layer.showOnAOD = false
        XCTAssertTrue(layer.isVisible(in: .locked))
        XCTAssertFalse(layer.isVisible(in: .unlocked))
        layer.isVisible = false
        XCTAssertFalse(layer.isVisible(in: .locked))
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
