import CoreGraphics
import Foundation

/// Собирает новый descriptor обоев для PosterBoard (CollectionsPoster) в формате
/// статичных ParameterizedCA-обоев: один кадр `assets/lock.png` и `assets/home.png`.
///
/// Формат повторяет `.tendies`-пакет swiss-knife (TendiesExporter.swift, AGPL-3.0),
/// который, в свою очередь, основан на подходе PosterLab (MIT, © 2026 gerdaroot).
/// Файлы пишутся в отдельную папку descriptor'а, существующие обои не изменяются.
struct PasscodePoster {
    struct File {
        let path: String
        let data: Data
    }

    /// Имя папки-descriptor'а (UUID в верхнем регистре, как в настоящих .tendies).
    let folderName: String
    /// Числовой идентификатор обоев.
    let posterID: Int
    /// Имя обоев, которое увидит пользователь в галерее PosterBoard.
    let displayName: String
    let files: [File]
}

enum PasscodePosterBuilder {
    private typealias File = PasscodePoster.File

    static func make(lockPNG: Data, homePNG: Data? = nil, motion: WallpaperMotion? = nil, pixelSize: CGSize, name: String,
                     posterID: Int? = nil, folderName: String? = nil) -> PasscodePoster? {
        guard !lockPNG.isEmpty, pixelSize.width > 1, pixelSize.height > 1 else { return nil }
        let id = posterID ?? Int.random(in: 10000...99999)
        let displayName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Tendies" : name
        let safeName = asciiName(displayName)
        let bundleName = "\(id).\(safeName)-any.wallpaper"
        let contentsPrefix = "versions/1/contents"
        let wallpaperRoot = "\(contentsPrefix)/\(bundleName)"
        let caRoot = "\(wallpaperRoot)/wallpaper.ca"
        let folder = (folderName ?? UUID().uuidString).uppercased()

        guard let providerInfo = PosterArchive.providerInfo(),
              let complicationLayout = PosterArchive.complicationLayout(),
              let otherMetadata = PosterArchive.otherMetadata(name: displayName),
              let configurableOptions = PosterArchive.configurableOptions() else { return nil }

        let userInfo: [String: Any] = [
            "posterEnvironmentOverrides": Data("{}".utf8),
            "wallpaperRepresentingFileName": bundleName,
            "wallpaperRepresentingIdentifier": String(id)
        ]
        let posterID: Int = id
        let assetEntry: [String: Any] = [
            "assetFileName": "wallpaper.ca",
            "identifier": posterID,
            "name": displayName,
            "type": "ParameterizedCA"
        ]
        let lockAndHomeEntry: [String: Any] = ["default": assetEntry]
        let assetsEntry: [String: Any] = ["lockAndHome": lockAndHomeEntry]
        let wallpaperPlist: [String: Any] = [
            "appearanceAware": false,
            "assets": assetsEntry,
            "contentVersion": 1.07,
            "family": "TendiesMaker",
            "identifier": posterID,
            "logicalScreenClass": "any",
            "name": displayName,
            "preferredProminentColor": ["default": "#FFFFFF"],
            "version": 6
        ]
        guard let userInfoData = binaryPlist(userInfo),
              let wallpaperData = binaryPlist(wallpaperPlist) else { return nil }

        var files: [File] = []
        files.append(File(path: "com.apple.posterkit.role.identifier", data: Data("PRPosterRoleLockScreen".utf8)))
        files.append(File(path: "com.apple.posterkit.provider.descriptor.identifier", data: Data(String(id).utf8)))
        files.append(File(path: "providerInfo.plist", data: providerInfo))
        files.append(File(path: "versions/1/com.apple.posterkit.provider.instance.complicationLayout.plist", data: complicationLayout))
        files.append(File(path: "\(contentsPrefix)/com.apple.posterkit.provider.contents.otherMetadata.plist", data: otherMetadata))
        files.append(File(path: "\(contentsPrefix)/.com.apple.posterkit.provider.contents.configurableOptions.plist", data: configurableOptions))
        files.append(File(path: "\(contentsPrefix)/com.apple.posterkit.provider.contents.userInfo", data: userInfoData))
        files.append(File(path: "\(wallpaperRoot)/Wallpaper.plist", data: wallpaperData))
        files.append(File(path: "\(caRoot)/assetManifest.caml", data: Data(CAML.assetManifest.utf8)))
        files.append(File(path: "\(caRoot)/index.xml", data: Data(CAML.indexXML.utf8)))
        files.append(File(path: "\(caRoot)/main.caml", data: Data(CAML.wallpaper(motion: motion).utf8)))
        files.append(File(path: "\(caRoot)/assets/lock.png", data: lockPNG))
        files.append(File(path: "\(caRoot)/assets/home.png", data: homePNG ?? lockPNG))

        if let motion {
            guard motion.duration.isFinite, motion.duration > 0, (2...120).contains(motion.lock.count), (2...120).contains(motion.home.count) else { return nil }
            for (prefix, frames) in [("lock", motion.lock), ("home", motion.home)] {
                for (i, data) in frames.enumerated() {
                    files.append(File(path: "\(caRoot)/assets/\(prefix)-frame-\(i).jpg", data: data))
                }
            }
        }
        return PasscodePoster(folderName: folder, posterID: id, displayName: displayName, files: files)
    }

    private static func binaryPlist(_ object: Any) -> Data? {
        try? PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
    }

    /// Имя файла-обёртки должно быть ASCII: всё остальное заменяем на дефис.
    static func asciiName(_ value: String) -> String {
        let folded = value.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = String(folded.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        let compact = mapped.replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return compact.isEmpty ? "Tendies" : String(compact.prefix(48))
    }
}

/// XML-описания CAML (CoreAnimation markup language) для статичных обоев.
private enum CAML {
    static let assetManifest = """
    <?xml version="1.0" encoding="UTF-8"?>
    <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
      <MicaAssetManifest><modules type="NSArray"/></MicaAssetManifest>
    </caml>
    """

    static let indexXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><dict>
      <key>assetManifest</key><string>assetManifest.caml</string>
      <key>documentWidth</key><real>390</real>
      <key>documentHeight</key><real>844</real>
      <key>geometryFlipped</key><false/>
      <key>rootDocument</key><string>main.caml</string>
      <key>scalesToFitInPlayer</key><true/>
    </dict></plist>
    """

    // contents CAKeyframeAnimation layout verified against Pocket-Poster VideoHandler.swift (GPL-3.0).
    static func wallpaper(motion: WallpaperMotion?) -> String {
        guard let motion else { return staticWallpaper }
        func animation(_ prefix: String, _ count: Int) -> String {
            let values = (0..<count).map { "<CGImage src=\"assets/\(prefix)-frame-\($0).jpg\"/>" }.joined()
            return "<animations><animation type=\"CAKeyframeAnimation\" calculationMode=\"discrete\" keyPath=\"contents\" beginTime=\"1e-100\" duration=\"\(motion.duration)\" removedOnCompletion=\"0\" repeatCount=\"inf\" repeatDuration=\"0\" speed=\"1\" timeOffset=\"0\" autoreverses=\"0\"><values>\(values)</values></animation></animations>"
        }
        return staticWallpaper
            .replacingOccurrences(of: "<contents type=\"CGImage\" src=\"assets/lock.png\"/>", with: "<contents type=\"CGImage\" src=\"assets/lock.png\"/>" + animation("lock", motion.lock.count))
            .replacingOccurrences(of: "<contents type=\"CGImage\" src=\"assets/home.png\"/>", with: "<contents type=\"CGImage\" src=\"assets/home.png\"/>" + animation("home", motion.home.count))
    }

    static let staticWallpaper = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!-- TendiesMaker: static ParameterizedCA; CAML approach from PosterLab (MIT) via swiss-knife (AGPL-3.0). -->
    <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
      <CALayer id="root" name="Root Layer" bounds="0 0 390 844" position="195 422" geometryFlipped="0" backgroundColor="0 0 0 1" allowsEdgeAntialiasing="1" allowsGroupOpacity="1" contentsFormat="RGBA8" cornerCurve="circular">
        <style>
          <wallpaperBackgroundAssetNames type="NSArray"/>
          <wallpaperFloatingAssetNames type="NSArray"/>
          <wallpaperParallaxGroups type="NSArray"/>
          <wallpaperPropertyGroups type="NSArray">
            <NSDictionary>
              <image type="null"/><keyPath type="string" value="opacity"/>
              <layerName type="string" value="Lock Background"/>
              <v_home type="real" value="0"/><v_lock type="real" value="1"/><v_sleep type="real" value="1"/>
              <view type="string" value="Background"/>
            </NSDictionary>
            <NSDictionary>
              <image type="null"/><keyPath type="string" value="opacity"/>
              <layerName type="string" value="Home Background"/>
              <v_home type="real" value="1"/><v_lock type="real" value="0"/><v_sleep type="real" value="0"/>
              <view type="string" value="Background"/>
            </NSDictionary>
          </wallpaperPropertyGroups>
        </style>
        <sublayers>
          <CALayer id="background" name="BACKGROUND" bounds="0 0 390 844" position="195 422" geometryFlipped="0" masksToBounds="1">
            <sublayers>
              <CALayer id="lock" name="Lock Background" bounds="0 0 390 844" position="195 422" geometryFlipped="0" opacity="1">
                <contents type="CGImage" src="assets/lock.png"/>
              </CALayer>
              <CALayer id="home" name="Home Background" bounds="0 0 390 844" position="195 422" geometryFlipped="0" opacity="0">
                <contents type="CGImage" src="assets/home.png"/>
              </CALayer>
            </sublayers>
          </CALayer>
          <CALayer id="floating" name="FLOATING" bounds="0 0 390 844" position="195 422" geometryFlipped="0"/>
        </sublayers>
      </CALayer>
    </caml>
    """
}

/// Минимальный NSKeyedArchiver-писатель для plist-метаданных PosterBoard.
private final class KeyedArchiveBuilder {
    private var objects: [Any] = ["$null"]
    var null: [String: Int] { ["CF$UID": 0] }

    @discardableResult
    func add(_ object: Any) -> [String: Int] {
        objects.append(object)
        return ["CF$UID": objects.count - 1]
    }

    @discardableResult
    func addClass(_ names: [String]) -> [String: Int] {
        let entry: [String: Any] = ["$classname": names.first ?? "NSObject", "$classes": names]
        return add(entry)
    }

    func data(root: [String: Int]) throws -> Data {
        let plist: [String: Any] = [
            "$version": 100000,
            "$archiver": "NSKeyedArchiver",
            "$top": ["root": root],
            "$objects": objects
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }
}

/// Метаданные обоев PosterBoard (провайдер, метаданные, layout, опции).
private enum PosterArchive {
    static func providerInfo() -> Data? {
        do {
            let archive = KeyedArchiveBuilder()
            let dateClass = archive.addClass(["NSDate", "NSObject"])
            let dictionaryClass = archive.addClass(["NSMutableDictionary", "NSDictionary", "NSObject"])
            let key = archive.add("kConfigurationLastUseDateKey")
            let date = archive.add(["$class": dateClass, "NS.time": Date().timeIntervalSinceReferenceDate] as [String: Any])
            let root = archive.add(["$class": dictionaryClass, "NS.keys": [key], "NS.objects": [date]] as [String: Any])
            return try archive.data(root: root)
        } catch {
            return nil
        }
    }

    static func otherMetadata(name: String) -> Data? {
        do {
            let archive = KeyedArchiveBuilder()
            let cls = archive.addClass(["PRPosterMetadata", "NSObject"])
            let displayName = archive.add(name)
            return try archive.data(root: archive.add(["$class": cls, "displayNameLocalizationKey": displayName] as [String: Any]))
        } catch {
            return nil
        }
    }

    static func complicationLayout() -> Data? {
        do {
            let archive = KeyedArchiveBuilder()
            let arrayClass = archive.addClass(["NSArray", "NSObject"])
            let layoutClass = archive.addClass(["PRPosterComplicationLayout", "NSObject"])
            let empty = archive.add(["NS.objects": [], "$class": arrayClass] as [String: Any])
            let root = archive.add(["$class": layoutClass, "inlineComplication": archive.null, "complications": empty] as [String: Any])
            return try archive.data(root: root)
        } catch {
            return nil
        }
    }

    static func configurableOptions() -> Data? {
        do {
            let archive = KeyedArchiveBuilder()
            let arrayClass = archive.addClass(["NSArray", "NSObject"])
            let homeClass = archive.addClass(["PRPosterDescriptorHomeScreenConfiguration", "NSObject"])
            let optionsClass = archive.addClass(["PRPosterConfigurableOptions", "NSObject"])
            let empty = archive.add(["NS.objects": [], "$class": arrayClass] as [String: Any])
            let home = archive.add([
                "$class": homeClass,
                "preferredStyle": 0,
                "preferredSolidColors": archive.null,
                "preferredGradientColors": archive.null,
                "allowsModifyingLegibilityBlur": true
            ] as [String: Any])
            let root = archive.add([
                "$class": optionsClass,
                "preferredHomeScreenConfiguration": home,
                "displayNameLocalizationKey": archive.null,
                "preferredTimeFontConfigurations": empty,
                "preferredTitleColors": empty
            ] as [String: Any])
            return try archive.data(root: root)
        } catch {
            return nil
        }
    }
}
