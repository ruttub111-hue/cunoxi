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

    // MARK: - Экран код-пароля (v5)

    func testPasscodePhotoSettingsClampsNormalizesAndRotates() {
        var neutral = PasscodePhotoSettings()
        XCTAssertTrue(neutral.isNeutral)
        XCTAssertFalse(neutral.hasColorEdits)
        XCTAssertEqual(neutral.totalAngle, 0)

        var settings = PasscodePhotoSettings()
        settings.zoom = 99
        settings.angle = -999
        settings.quarterTurns = 5
        settings.offsetX = 2
        settings.offsetY = -2
        settings.fit = .fit
        settings.filter = .noir
        settings.brightness = 5
        settings.contrast = -5
        settings.saturation = 9
        settings.temperature = -9
        settings.tint = 9

        let normalized = settings.normalized()
        XCTAssertEqual(normalized.zoom, PasscodePhotoSettings.zoomRange.upperBound)
        XCTAssertEqual(normalized.angle, PasscodePhotoSettings.angleRange.lowerBound)
        XCTAssertEqual(normalized.quarterTurns, 1)
        XCTAssertEqual(normalized.offsetX, 0.5)
        XCTAssertEqual(normalized.offsetY, -0.5)
        XCTAssertEqual(normalized.fit, .fit)
        XCTAssertEqual(normalized.filter, .noir)
        XCTAssertEqual(normalized.brightness, 0.5)
        XCTAssertEqual(normalized.contrast, -0.5)
        XCTAssertEqual(normalized.saturation, 1.0)
        XCTAssertEqual(normalized.temperature, -1.0)
        XCTAssertEqual(normalized.tint, 1.0)
        XCTAssertEqual(normalized.totalAngle, -90)
        XCTAssertFalse(normalized.isNeutral)
        XCTAssertTrue(normalized.hasColorEdits)

        var rotation = PasscodePhotoSettings()
        rotation.rotateQuarter(-1)
        XCTAssertEqual(rotation.quarterTurns, 3)
        XCTAssertEqual(rotation.totalAngle, 270)
        rotation.rotateQuarter(1)
        XCTAssertEqual(rotation.quarterTurns, 0)
        rotation.quarterTurns = -2
        XCTAssertEqual(rotation.normalized().quarterTurns, 2)
        rotation.flipHorizontalAxis()
        rotation.flipVerticalAxis()
        XCTAssertTrue(rotation.flipHorizontal)
        XCTAssertTrue(rotation.flipVertical)
        rotation.zoom = 2.5
        rotation.angle = 12
        rotation.offsetX = 0.2
        rotation.offsetY = -0.3
        rotation.fit = .fit
        rotation.filter = .warm
        rotation.saturation = 0.4
        rotation.reset()
        XCTAssertEqual(rotation, .neutral)
        XCTAssertFalse(rotation.hasColorEdits)
        XCTAssertTrue(rotation.isNeutral)
    }

    func testPasscodeTelephonyStandardFileNames() {
        let key2 = PasscodeTelephony.standardFileNames(key: "2", languages: ["ru"], boldSuffixes: [""])
        XCTAssertEqual(key2, ["ru-2-A B C--white.png"])
        let key1Bold = PasscodeTelephony.standardFileNames(key: "1", languages: ["en"], boldSuffixes: ["-bold"])
        XCTAssertEqual(key1Bold, ["en-1---white-bold.png"])
        let key0 = PasscodeTelephony.standardFileNames(key: "0", languages: ["ru"], boldSuffixes: [""])
        XCTAssertEqual(key0, ["ru-0---white.png", "ru-0-+--white.png"])
        let both = PasscodeTelephony.standardFileNames(key: "7", languages: ["ru", "en"], boldSuffixes: ["", "-bold"])
        XCTAssertEqual(both.count, 4)
        XCTAssertTrue(both.contains("ru-7-P Q R S--white.png"))
        XCTAssertTrue(both.contains("en-7-P Q R S--white-bold.png"))

        XCTAssertEqual(PasscodeKeypadLayout.rows.count, 4)
        XCTAssertEqual(PasscodeKeypadLayout.rows[3], ["", "0", ""])
        XCTAssertEqual(PasscodeKeypadLayout.subtext(for: "9"), "W X Y Z")
        XCTAssertEqual(PasscodeKeypadLayout.gridPosition(for: "0").row, 3)
        XCTAssertEqual(PasscodeKeypadLayout.gridPosition(for: "0").column, 1)
        XCTAssertEqual(PasscodeKeypadLayout.keyOrder, ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
        XCTAssertEqual(PasscodeTelephony.directoryNames, ["TelephonyUI-10", "TelephonyUI-9", "TelephonyUI-8"])
    }

    func testTelephonyDirectoryDiscoveryAndTargetPaths() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("telephony-tests-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let dir10 = root.appendingPathComponent("TelephonyUI-10", isDirectory: true)
        let dir8 = root.appendingPathComponent("TelephonyUI-8", isDirectory: true)
        let other = root.appendingPathComponent("OtherCache", isDirectory: true)
        try fm.createDirectory(at: dir10, withIntermediateDirectories: true)
        try fm.createDirectory(at: dir8, withIntermediateDirectories: true)
        try fm.createDirectory(at: other, withIntermediateDirectories: true)

        // Существующие файлы: совпадения по шаблонам swiss-knife + посторонние PNG.
        for name in [
            "ru-2-A B C--white.png",
            "custom-7-foo--white.png",
            "other-2-5--dark.png",
            "x_0_@2x.png",
            "notes.png",
            "readme.txt"
        ] {
            try Data([1, 2, 3]).write(to: dir10.appendingPathComponent(name))
        }
        try Data([1]).write(to: dir8.appendingPathComponent("en-1---white.png"))

        let dirs = PasscodeThemeEngine.existingTelephonyDirectories(cachesRoot: root.path, fileManager: fm)
        XCTAssertEqual(dirs.map { ($0 as NSString).lastPathComponent }, ["TelephonyUI-10", "TelephonyUI-8"])

        let names = PasscodeThemeEngine.collectRelativeTargetNames(in: dir10.path, languages: ["ru"],
                                                                  boldSuffixes: [""], fileManager: fm)
        // Совпадение с существующим именем не дублируется стандартным.
        XCTAssertEqual(names["2"]?.filter { $0 == "ru-2-A B C--white.png" }.count, 1)
        XCTAssertTrue(names["2"]?.contains("ru-2-A B C--white.png") ?? false)
        XCTAssertTrue(names["7"]?.contains("custom-7-foo--white.png") ?? false)
        XCTAssertTrue(names["7"]?.contains("ru-7-P Q R S--white.png") ?? false)
        XCTAssertTrue(names["5"]?.contains("other-2-5--dark.png") ?? false)
        XCTAssertTrue(names["0"]?.contains("x_0_@2x.png") ?? false)
        XCTAssertTrue(names["0"]?.contains("ru-0---white.png") ?? false)
        XCTAssertTrue(names["0"]?.contains("ru-0-+--white.png") ?? false)
        XCTAssertTrue(names["1"]?.contains("ru-1---white.png") ?? false)
        XCTAssertFalse(names.values.flatMap { $0 }.contains("notes.png"))
        XCTAssertFalse(names.values.flatMap { $0 }.contains("readme.txt"))
        for key in PasscodeKeypadLayout.keyOrder {
            let list = try XCTUnwrap(names[key])
            XCTAssertEqual(Set(list).count, list.count, "дубли для ключа \(key)")
        }

        let targets = PasscodeThemeEngine.targetPaths(inDirectories: [dir10.path], languages: ["ru"],
                                                      boldSuffixes: [""], fileManager: fm)
        let paths = targets.map { $0.path }
        XCTAssertEqual(Set(paths).count, paths.count)
        XCTAssertTrue(paths.contains(dir10.path + "/ru-2-A B C--white.png"))
        XCTAssertTrue(paths.contains(dir10.path + "/custom-7-foo--white.png"))
        XCTAssertTrue(paths.contains(dir10.path + "/ru-0-+--white.png"))
        let keysInOrder = targets.map { $0.key }
        XCTAssertEqual(keysInOrder.first, "1")
        XCTAssertEqual(keysInOrder.last, "0")
    }

    func testPasscodeThemeManifestRoundTripAndBackupNames() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("manifest-tests-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: dir) }
        let url = dir.appendingPathComponent("nested/manifest.json")

        var manifest = PasscodeThemeManifest()
        manifest.files.append(PasscodeBackupRecord(targetPath: "/private/var/mobile/Library/Caches/TelephonyUI-10/ru-1---white.png",
                                                   backupFileName: PasscodeThemeEngine.backupFileName(for: "/private/var/mobile/Library/Caches/TelephonyUI-10/ru-1---white.png")))
        manifest.files.append(PasscodeBackupRecord(targetPath: "/private/var/mobile/Library/Caches/TelephonyUI-10/en-1---white-bold.png",
                                                   backupFileName: nil))
        manifest.installedPosters.append("/private/var/mobile/Containers/Data/Application/X/Library/Application Support/PRBPosterExtensionDataStore/61/Extensions/com.apple.WallpaperKit.CollectionsPoster/descriptors/ABC")

        XCTAssertTrue(manifest.files[0].backupFileName?.hasPrefix("_private_var_mobile_Library_Caches_TelephonyUI-10_") ?? false)
        XCTAssertFalse(try XCTUnwrap(manifest.files[0].backupFileName).contains("/"))
        XCTAssertTrue(manifest.files[1].wasCreatedByUs)
        XCTAssertFalse(manifest.files[0].wasCreatedByUs)

        try PasscodeThemeEngine.saveManifest(manifest, to: url)
        XCTAssertTrue(fm.fileExists(atPath: url.path))
        let loaded = PasscodeThemeEngine.loadManifest(from: url)
        XCTAssertEqual(loaded, manifest)

        // Пустой манифест удаляет файл.
        try PasscodeThemeEngine.saveManifest(PasscodeThemeManifest(), to: url)
        XCTAssertFalse(fm.fileExists(atPath: url.path))
        XCTAssertEqual(PasscodeThemeEngine.loadManifest(from: url), PasscodeThemeManifest())
        XCTAssertEqual(PasscodeThemeEngine.shortName("/a/b/c/file.png"), "c/file.png")
    }

    func testPasscodePosterBuilderProducesParameterizedCADescriptor() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02, 0x03])
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: png, pixelSize: CGSize(width: 1170, height: 2532),
                                                              name: "Tendies Maker", posterID: 12345, folderName: "abc"))
        XCTAssertEqual(poster.folderName, "ABC")
        XCTAssertEqual(poster.posterID, 12345)
        XCTAssertEqual(poster.displayName, "Tendies Maker")

        var files: [String: Data] = [:]
        for file in poster.files { files[file.path] = file.data }
        XCTAssertEqual(files.count, poster.files.count, "пути файлов не должны повторяться")
        XCTAssertEqual(files["com.apple.posterkit.role.identifier"].flatMap { String(data: $0, encoding: .utf8) }, "PRPosterRoleLockScreen")
        XCTAssertEqual(files["com.apple.posterkit.provider.descriptor.identifier"].flatMap { String(data: $0, encoding: .utf8) }, "12345")

        let bundle = "12345.Tendies-Maker-any.wallpaper"
        let caRoot = "versions/1/contents/\(bundle)/wallpaper.ca"
        XCTAssertEqual(files["\(caRoot)/assets/lock.png"], png)
        XCTAssertEqual(files["\(caRoot)/assets/home.png"], png)
        let mainCAML = try XCTUnwrap(files["\(caRoot)/main.caml"].flatMap { String(data: $0, encoding: .utf8) })
        XCTAssertTrue(mainCAML.contains("assets/lock.png"))
        XCTAssertTrue(mainCAML.contains("assets/home.png"))
        XCTAssertFalse(mainCAML.lowercased().contains("<animation"))
        XCTAssertNotNil(files["\(caRoot)/index.xml"])
        XCTAssertNotNil(files["\(caRoot)/assetManifest.caml"])

        let wallpaperData = try XCTUnwrap(files["versions/1/contents/\(bundle)/Wallpaper.plist"])
        // Wallpaper.plist должен быть бинарным plist.
        XCTAssertEqual(String(data: wallpaperData.prefix(6), encoding: .ascii), "bplist")
        let wallpaper = try XCTUnwrap(try PropertyListSerialization.propertyList(from: wallpaperData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(wallpaper["version"] as? Int, 6)
        XCTAssertEqual(wallpaper["identifier"] as? Int, 12345)
        XCTAssertEqual(wallpaper["logicalScreenClass"] as? String, "any")
        XCTAssertEqual(wallpaper["name"] as? String, "Tendies Maker")
        let assets = try XCTUnwrap(wallpaper["assets"] as? [String: Any])
        let lockAndHome = try XCTUnwrap(assets["lockAndHome"] as? [String: Any])
        let asset = try XCTUnwrap(lockAndHome["default"] as? [String: Any])
        XCTAssertEqual(asset["type"] as? String, "ParameterizedCA")
        XCTAssertEqual(asset["assetFileName"] as? String, "wallpaper.ca")
        XCTAssertEqual(asset["identifier"] as? Int, 12345)

        let userInfoData = try XCTUnwrap(files["versions/1/contents/com.apple.posterkit.provider.contents.userInfo"])
        let userInfo = try XCTUnwrap(try PropertyListSerialization.propertyList(from: userInfoData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(userInfo["wallpaperRepresentingFileName"] as? String, bundle)
        XCTAssertEqual(userInfo["wallpaperRepresentingIdentifier"] as? String, "12345")
        XCTAssertEqual(userInfo["posterEnvironmentOverrides"] as? Data, Data("{}".utf8))

        // NSKeyedArchiver-метаданные должны быть XML-архивами с ожидаемыми классами/ключами.
        let providerData = try XCTUnwrap(files["providerInfo.plist"])
        let provider = try XCTUnwrap(try PropertyListSerialization.propertyList(from: providerData, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(provider["$archiver"] as? String, "NSKeyedArchiver")
        let providerObjects = try XCTUnwrap(provider["$objects"] as? [Any])
        XCTAssertTrue(providerObjects.contains { ($0 as? String) == "kConfigurationLastUseDateKey" })
        XCTAssertTrue(providerObjects.contains { item in
            guard let dict = item as? [String: Any] else { return false }
            return (dict["$classname"] as? String) == "NSDate"
        })

        let metadataData = try XCTUnwrap(files["versions/1/contents/com.apple.posterkit.provider.contents.otherMetadata.plist"])
        let metadata = try XCTUnwrap(try PropertyListSerialization.propertyList(from: metadataData, options: [], format: nil) as? [String: Any])
        let metadataObjects = try XCTUnwrap(metadata["$objects"] as? [Any])
        XCTAssertTrue(metadataObjects.contains { ($0 as? String) == "Tendies Maker" })
        XCTAssertTrue(metadataObjects.contains { item in
            guard let dict = item as? [String: Any] else { return false }
            return (dict["$classname"] as? String) == "PRPosterMetadata"
        })

        XCTAssertNotNil(files["versions/1/com.apple.posterkit.provider.instance.complicationLayout.plist"])
        XCTAssertNotNil(files["versions/1/contents/.com.apple.posterkit.provider.contents.configurableOptions.plist"])

        // Пустой PNG не принимается; имя файла-обёртки очищается.
        XCTAssertNil(PasscodePosterBuilder.make(lockPNG: Data(), pixelSize: CGSize(width: 100, height: 200), name: "X"))
        XCTAssertEqual(PasscodePosterBuilder.asciiName("Tendies: Maker / v2"), "Tendies-Maker-v2")
        XCTAssertTrue(PasscodePosterBuilder.asciiName("!!!").count > 0)
        XCTAssertFalse(PasscodePosterBuilder.asciiName("!!!").contains("!"))
    }

    func testPasscodeKeypadCanvasAndRenderer() throws {
        XCTAssertEqual(PasscodePhotoRenderer.keypadCanvasSize(forScreen: CGSize(width: 1170, height: 2532)),
                       CGSize(width: 915, height: 1148))
        XCTAssertEqual(PasscodePhotoRenderer.keypadCanvasSize(forScreen: CGSize(width: 1179, height: 2556)),
                       CGSize(width: 924, height: 1160))
        XCTAssertEqual(PasscodePhotoRenderer.keypadCanvasSize(forScreen: CGSize(width: 1206, height: 2622)),
                       CGSize(width: 939, height: 1192))
        XCTAssertEqual(PasscodePhotoRenderer.keypadCanvasSize(forScreen: CGSize(width: 1260, height: 2736)),
                       CGSize(width: 987, height: 1268))
        XCTAssertEqual(PasscodePhotoRenderer.keypadCanvasSize(forScreen: CGSize(width: 1320, height: 2868)),
                       CGSize(width: 1032, height: 1328))

        let canvas = CGSize(width: 915, height: 1148)
        let layout = PasscodeKeypadRenderer.layout(forCanvas: canvas)
        XCTAssertEqual(layout.cellSize, CGSize(width: 305, height: 287))
        XCTAssertEqual(layout.circleRect.width, 229)
        XCTAssertEqual(layout.circleRect.height, 229)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 150, height: 300))
            UIColor.blue.setFill(); context.fill(CGRect(x: 150, y: 0, width: 150, height: 300))
        }
        var settings = PasscodePhotoSettings()
        settings.zoom = 1.3
        settings.angle = 15
        settings.rotateQuarter(1)
        settings.flipHorizontalAxis()
        settings.filter = .sepia
        settings.saturation = 0.2
        let keys = PasscodeKeypadRenderer.renderKeyPNGs(base: source, settings: settings, canvas: canvas)
        XCTAssertEqual(Set(keys.keys), Set(PasscodeKeypadLayout.keyOrder))
        let data = try XCTUnwrap(keys["5"])
        let image = try XCTUnwrap(UIImage(data: data))
        let cg = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(cg.width, 305)
        XCTAssertEqual(cg.height, 287)

        let bytes = try pixels(cg)
        // Угол клетки прозрачный (PNG без фона), центр круга — непрозрачный.
        XCTAssertEqual(bytes[3], 0)
        let centerIndex = ((287 / 2) * 305 + (305 / 2)) * 4 + 3
        XCTAssertGreaterThan(bytes[centerIndex], 200)
    }

    func testPasscodePhotoRendererProducesRequestedSizesAndFilters() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
            UIColor.blue.setFill(); context.fill(CGRect(x: 200, y: 0, width: 200, height: 300))
        }
        let target = CGSize(width: 180, height: 390)
        let neutral = try XCTUnwrap(PasscodePhotoRenderer.renderWallpaper(photo: source, settings: .neutral, targetSize: target))
        let neutralCG = try XCTUnwrap(neutral.cgImage)
        XCTAssertEqual(neutralCG.width, 180)
        XCTAssertEqual(neutralCG.height, 390)

        for filter in PasscodePhotoFilter.allCases {
            var settings = PasscodePhotoSettings()
            settings.filter = filter
            settings.brightness = 0.1
            settings.contrast = 0.15
            settings.saturation = -0.2
            settings.temperature = 0.3
            settings.tint = filter == .sepia ? 0.2 : -0.2
            settings.fit = filter == .vivid ? .fit : .fill
            settings.zoom = 1.4
            settings.angle = 20
            settings.rotateQuarter(1)
            settings.flipVerticalAxis()
            settings.offsetX = 0.1
            settings.offsetY = -0.1
            let rendered = try XCTUnwrap(PasscodePhotoRenderer.renderWallpaper(photo: source, settings: settings, targetSize: target))
            let cg = try XCTUnwrap(rendered.cgImage)
            XCTAssertEqual(cg.width, 180, "фильтр \(filter.rawValue)")
            XCTAssertEqual(cg.height, 390, "фильтр \(filter.rawValue)")
        }

        XCTAssertEqual(PasscodePhotoFilter.allCases.count, 8)
        XCTAssertEqual(PasscodePhotoFit.allCases.map { $0.title }, ["Заполнить", "Вписать", "Растянуть"])
        XCTAssertNil(PasscodePhotoRenderer.wallpaper(base: source, settings: .neutral, targetSize: .zero))
        XCTAssertNil(PasscodePhotoRenderer.wallpaper(base: source, settings: .neutral, targetSize: CGSize(width: 100, height: 0)))
        XCTAssertEqual(PasscodePhotoRenderer.adjusted(UIImage(), settings: .neutral)?.size.width ?? 0, 0)
    }

    func testSlicedKeysHaveDifferentArtworkAndLegacyModeRepeats() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 150, height: 400))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 150, y: 0, width: 150, height: 400))
        }
        var settings = PasscodePhotoSettings.neutral
        let repeated = PasscodeKeypadRenderer.renderKeyPNGs(base: image, settings: settings, canvas: image.size)
        XCTAssertEqual(repeated["1"], repeated["3"])
        settings.sliceKeys = true
        let sliced = PasscodeKeypadRenderer.renderKeyPNGs(base: image, settings: settings, canvas: image.size)
        XCTAssertEqual(sliced.count, 10)
        XCTAssertNotEqual(try XCTUnwrap(sliced["1"]), try XCTUnwrap(sliced["3"]))
        let key = try XCTUnwrap(UIImage(data: XCTUnwrap(sliced["1"]))?.cgImage)
        XCTAssertEqual(try pixels(key)[3], 0, "PNG corners remain transparent")
    }

    func testV5SettingsDecodeWithoutSliceField() throws {
        let original = try JSONEncoder().encode(PasscodePhotoSettings.neutral)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        fields.removeValue(forKey: "sliceKeys")
        let oldData = try JSONSerialization.data(withJSONObject: fields)
        let decoded = try JSONDecoder().decode(PasscodePhotoSettings.self, from: oldData)
        XCTAssertNil(decoded.sliceKeys)
        XCTAssertEqual(decoded.fit, .fill)
    }

    func testPosterKeepsDistinctLockAndHomeImages() throws {
        let lock = Data([1, 2, 3])
        let home = Data([4, 5, 6])
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: lock, homePNG: home,
            pixelSize: CGSize(width: 1179, height: 2556), name: "My project"))
        XCTAssertEqual(poster.files.first { $0.path.hasSuffix("/assets/lock.png") }?.data, lock)
        XCTAssertEqual(poster.files.first { $0.path.hasSuffix("/assets/home.png") }?.data, home)
        let legacy = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: lock,
            pixelSize: CGSize(width: 1179, height: 2556), name: "Legacy"))
        XCTAssertEqual(legacy.files.first { $0.path.hasSuffix("/assets/home.png") }?.data, lock)
    }

    func testMissingProjectImagesFailBeforeSystemInstallation() {
        let missing = SavedWallpaper(name: "Missing", states: ["Lock", "Unlock"])
        let result = ProjectWallpaperApplication.install(missing)
        XCTAssertFalse(result.installed)
        XCTAssertFalse(result.posterOpened)
        XCTAssertNotNil(result.errorMessage)
    }

    func testIndependentKeyArtworkDoesNotPopulateOtherDigits() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 80), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 60, height: 80))
            UIColor.blue.setFill(); context.fill(CGRect(x: 60, y: 0, width: 60, height: 80))
        }
        let source = PasscodeArtwork(image: image)
        let screen = CGSize(width: 1170, height: 2532)
        let first = IndependentKeyRenderer.render(["1": source], screen: screen)
        XCTAssertEqual(Set(first.keys), Set(["1"]))
        XCTAssertNil(first["2"])
        let withAnother = IndependentKeyRenderer.render(["1": source, "8": source], screen: screen)
        XCTAssertEqual(first["1"], withAnother["1"])
        XCTAssertEqual(withAnother.count, 2)
        let png = try XCTUnwrap(first["1"])
        let cg = try XCTUnwrap(UIImage(data: png)?.cgImage)
        let bytes = try pixels(cg)
        XCTAssertEqual(bytes[3], 0, "PNG corners remain transparent")
        let layout = PasscodeKeypadRenderer.layout(forCanvas: PasscodePhotoRenderer.keypadCanvasSize(forScreen: screen))
        let y = Int(layout.circleRect.midY)
        let left = (y * cg.width + Int(layout.circleRect.midX - layout.circleRect.width * 0.2)) * 4
        let right = (y * cg.width + Int(layout.circleRect.midX + layout.circleRect.width * 0.2)) * 4
        XCTAssertGreaterThan(bytes[left], bytes[left + 2], "left half of the full photo is visible")
        XCTAssertGreaterThan(bytes[right + 2], bytes[right], "right half of the full photo is visible")
    }

    func testBackgroundOnlyDoesNotGenerateAnyKeyImages() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 100), format: format).image { context in
            UIColor.green.setFill(); context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
        }
        let screen = CGSize(width: 100, height: 200)
        XCTAssertTrue(IndependentKeyRenderer.render([:], screen: screen).isEmpty)
        let result = try XCTUnwrap(IndependentKeyRenderer.background(PasscodeArtwork(image: image), screen: screen))
        XCTAssertEqual(result.cgImage?.width, 100)
        XCTAssertEqual(result.cgImage?.height, 200)
    }

    func testBundledDevicePhotoCatalogHasAllEightReferences() throws {
        let required = Set(["iPhone XS", "iPhone 11 Pro", "iPhone 12 Pro", "iPhone 13 Pro", "iPhone 14 Pro", "iPhone 15 Pro", "iPhone 16 Pro", "iPhone 17 Pro"])
        XCTAssertTrue(required.isSubset(of: Set(DevicePhoto.all.map(\.model))))
        for entry in DevicePhoto.all { XCTAssertNotNil(entry.image, entry.model) }
        XCTAssertEqual(DeviceIdentity.models["iPhone18,1"], "iPhone 17 Pro")
    }

    @MainActor func testDeviceWallpaperSizeIsPortrait() {
        let size = PasscodePhotoRenderer.wallpaperSize()
        XCTAssertGreaterThan(size.width, 0)
        XCTAssertGreaterThanOrEqual(size.height, size.width)
    }

    @MainActor func testStudioKeepsKeysIndependentAndCombinedGesturesCompose() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 50), format: format).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 50, height: 50))
        }
        let studio = PasscodeStudio()
        studio.add(image, digit: "1")
        studio.add(image, digit: "8")
        let untouched = try XCTUnwrap(studio.snapshot.layers.first { $0.digit == "1" })
        studio.beginGesture("move")
        studio.gesture(move: CGSize(width: 20, height: 30))
        studio.beginGesture("scale")
        studio.gesture(scale: 1.5)
        XCTAssertEqual(studio.selected?.transform.x, 20)
        XCTAssertEqual(studio.selected?.transform.scale, 1.5)
        studio.endGesture("scale")
        studio.gesture(move: CGSize(width: 25, height: 35))
        XCTAssertEqual(studio.selected?.transform.scale, 1.5)
        studio.endGesture("move")
        XCTAssertEqual(studio.snapshot.layers.first { $0.id == untouched.id }?.transform, untouched.transform)
        let keys = StudioRenderer.keyPNGs(studio.snapshot, screen: CGSize(width: 1170, height: 2532))
        XCTAssertEqual(Set(keys.keys), Set(["1", "8"]))
        studio.undo()
        XCTAssertEqual(studio.selected?.transform.x, 0)
        studio.redo()
        XCTAssertEqual(studio.selected?.transform.x, 25)
    }

    func testSnowIsAnimatedAndLoopIsSeamless() throws {
        let data = ParticlesLayerData(style: .snow, density: 0.6, speed: 0.4)
        let size = CGSize(width: 196, height: 426)
        let first = try XCTUnwrap(ParticleSimulation.image(data: data, size: size, time: 1).pngData())
        let later = try XCTUnwrap(ParticleSimulation.image(data: data, size: size, time: 2).pngData())
        let loop = try XCTUnwrap(ParticleSimulation.image(data: data, size: size, time: 9).pngData())
        XCTAssertNotEqual(first, later)
        XCTAssertEqual(first, loop)
    }

    func testAnimatedPosterIncludesEveryFrameAndLoopInstructions() throws {
        let motion = WallpaperMotion(lock: [Data([1]), Data([2])], home: [Data([3]), Data([4])], duration: 8)
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: Data([1]), motion: motion,
            pixelSize: CGSize(width: 1170, height: 2532), name: "Snow"))
        let main = try XCTUnwrap(poster.files.first { $0.path.hasSuffix("main.caml") }?.data)
        let xml = try XCTUnwrap(String(data: main, encoding: .utf8))
        XCTAssertTrue(XMLParser(data: main).parse())
        XCTAssertTrue(xml.contains("CAKeyframeAnimation"))
        XCTAssertTrue(xml.contains("repeatCount=\"inf\""))
        XCTAssertTrue(xml.contains("duration=\"8.0\""))
        for prefix in ["lock", "home"] {
            for i in 0..<2 {
                let file = "assets/\(prefix)-frame-\(i).jpg"
                XCTAssertTrue(xml.contains(file))
                XCTAssertTrue(poster.files.contains { $0.path.hasSuffix(file) })
            }
        }
    }

    func testPassthmExportImportUsesRealTelephonyLayout() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 30, height: 30), format: format).image { c in
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 30, height: 30))
        }.pngData())
        let file = try StudioThemeArchive.export(["1": png], language: "ru", bold: true)
        defer { try? FileManager.default.removeItem(at: file) }
        let entries = ThemeZIP.read(try Data(contentsOf: file))
        XCTAssertNotNil(entries["TelephonyUI-10/ru-1---white-bold.png"])
        XCTAssertNotNil(entries["TelephonyUI-8/_big"])
        let imported = try StudioThemeArchive.read(file)
        XCTAssertEqual(Set(imported.keys), Set(["1"]))
        XCTAssertEqual(StudioThemeArchive.normalizedLanguage("../ru/"), "ru")
        XCTAssertTrue(ThemeZIP.read(Data([1, 2, 3])).isEmpty)
    }

    func testThemeZipSupportsDeflateArchives() throws {
        let archive = try XCTUnwrap(Data(base64Encoded: "UEsDBBQAAAAIALJ2k111r/L6HQAAAMAAAAAJAAAAZW50cnkuYmluC0nNS8lMLVZwSU3LSSxJVUjLrCgpLUpVCBki4gBQSwECFAAUAAAACACydpNdda/y+h0AAADAAAAACQAAAAAAAAAAAAAAgAEAAAAAZW50cnkuYmluUEsFBgAAAAABAAEANwAAAEQAAAAAAA=="))
        XCTAssertEqual(ThemeZIP.read(archive)["entry.bin"], Data(String(repeating: "Tendies Deflate fixture ", count: 8).utf8))
    }

    func testTendiesDescriptorImportKeepsAnimationAndResources() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 60), format: format).image { c in
            UIColor.systemBlue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 30, height: 60))
        }
        let png = try XCTUnwrap(image.pngData())
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: png,
            motion: WallpaperMotion(lock: [jpeg, jpeg], home: [jpeg, jpeg], duration: 8),
            pixelSize: image.size, name: "Animated sample"))
        let entries = Dictionary(uniqueKeysWithValues: poster.files.map { ("directory/descriptors/\(poster.folderName)/\($0.path)", $0.data) })
        let parsed = try TendiesArchive.parse(entries, name: "Incoming")
        let imported = try XCTUnwrap(parsed.posters.first)
        XCTAssertNotEqual(imported.folderName, poster.folderName)
        XCTAssertEqual(imported.displayName, "Animated sample")
        XCTAssertNotNil(parsed.lockPreview)
        let originalCAML = try XCTUnwrap(poster.files.first { $0.path.hasSuffix("main.caml") })
        XCTAssertEqual(imported.files.first { $0.path == originalCAML.path }?.data, originalCAML.data)
        for file in poster.files where file.path.contains("-frame-") {
            XCTAssertEqual(imported.files.first { $0.path == file.path }?.data, file.data)
        }
        let exported = try TendiesArchive.export(parsed.posters, name: "Round trip")
        defer { try? FileManager.default.removeItem(at: exported) }
        let again = try TendiesArchive.read(exported)
        XCTAssertEqual(again.posters.count, 1)
        XCTAssertEqual(again.posters.first?.files.first { $0.path.hasSuffix("main.caml") }?.data, originalCAML.data)
    }

    func testLegacyPNGOnlyTendiesBecomesInstallableDescriptor() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 30, height: 60), format: format).image { c in
            UIColor.green.setFill(); c.fill(CGRect(x: 0, y: 0, width: 30, height: 60))
        }.pngData())
        let parsed = try TendiesArchive.parse(["Lock.png": png, "Unlock.png": png], name: "Old export")
        XCTAssertEqual(parsed.posters.count, 1)
        XCTAssertTrue(parsed.posters[0].files.contains { $0.path.hasSuffix("main.caml") })
        XCTAssertTrue(parsed.posters[0].files.contains { $0.path == "providerInfo.plist" })
        XCTAssertThrowsError(try TendiesArchive.parse(["../escape": png, "Lock.png": png], name: "Invalid"))
    }

    func testIncompleteCAMLPackageIsRejectedBeforeInstallation() throws {
        let poster = try XCTUnwrap(PasscodePosterBuilder.make(lockPNG: Data([1]), pixelSize: CGSize(width: 30, height: 60), name: "Missing resource"))
        var files = Dictionary(uniqueKeysWithValues: poster.files.map { ("descriptors/\(poster.folderName)/\($0.path)", $0.data) })
        for key in files.keys.filter({ $0.hasSuffix("/assets/lock.png") }) { files.removeValue(forKey: key) }
        XCTAssertThrowsError(try TendiesArchive.parse(files, name: "Invalid"))
        XCTAssertThrowsError(try TendiesArchive.normalizedPath("/private/var/mobile/escape"))
        XCTAssertThrowsError(try TendiesArchive.normalizedPath("a/../../escape"))
        XCTAssertEqual(try TendiesArchive.normalizedPath("./descriptors/a/file.png"), "descriptors/a/file.png")
    }

    // MARK: - Custom Display (v12)

    func testResolutionSizeValidatesBoundsAndLabel() {
        XCTAssertTrue(ResolutionSize(width: 320, height: 480).isValid)
        XCTAssertTrue(ResolutionSize(width: 4096, height: 4096).isValid)
        XCTAssertFalse(ResolutionSize(width: 319, height: 480).isValid)
        XCTAssertFalse(ResolutionSize(width: 320, height: 479).isValid)
        XCTAssertFalse(ResolutionSize(width: 4097, height: 1080).isValid)
        XCTAssertFalse(ResolutionSize(width: 0, height: 0).isValid)
        XCTAssertTrue(ResolutionSize(width: -1170, height: 2532).isValid == false)
        XCTAssertEqual(ResolutionSize(width: 1170, height: 2532).label, "1170 × 2532")
        XCTAssertEqual(ResolutionSize(width: 1170, height: 2532), ResolutionSize(width: 1170, height: 2532))
        XCTAssertNotEqual(ResolutionSize(width: 1170, height: 2532), ResolutionSize(width: 1179, height: 2556))
    }

    func testDisplayPresetCatalogIsUniqueAndSorted() {
        let catalog = DisplayPreset.catalog
        XCTAssertFalse(catalog.isEmpty)
        XCTAssertEqual(Set(catalog.map(\.id)).count, catalog.count, "IDs must stay unique for SwiftUI ForEach")
        let totals = catalog.map { $0.width * $0.height }
        XCTAssertEqual(totals, totals.sorted(), "Presets should be ordered from smallest to largest")
        for preset in catalog {
            XCTAssertTrue(ResolutionSize(width: preset.width, height: preset.height).isValid, preset.name)
            XCTAssertGreaterThan(preset.height, preset.width, "All presets are portrait")
        }
        XCTAssertTrue(catalog.contains { $0.width == 1170 && $0.height == 2532 })
    }

    func testResolutionManagerConstantsAndErrors() {
        XCTAssertEqual(ResolutionManager.domain, "com.apple.iokit.IOMobileGraphicsFamily")
        XCTAssertEqual(ResolutionManager.prefsPlistName, "com.apple.iokit.IOMobileGraphicsFamily.plist")
        XCTAssertEqual(ResolutionManager.widthKey, "canvas_width")
        XCTAssertEqual(ResolutionManager.heightKey, "canvas_height")
        XCTAssertEqual(ResolutionManager.prefsDirectory, "/private/var/mobile/Library/Preferences")
        XCTAssertTrue(ResolutionManagerError.invalidBounds.localizedDescription.contains("320"))
        XCTAssertTrue(ResolutionManagerError.engineNotStarted.localizedDescription.contains("hotd0g"))
        XCTAssertTrue(ResolutionManagerError.verificationFailed.localizedDescription.contains("подтвердить"))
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
