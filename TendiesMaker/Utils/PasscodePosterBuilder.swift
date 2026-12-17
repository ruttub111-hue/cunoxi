import Foundation

/// Builds a PosterBoard "CollectionsPoster" descriptor that shows the passcode
/// wallpaper as a still image.
///
/// The layout mirrors the "VideoCAML" template used by Pocket Poster
/// (github.com/leminlimez/Pocket-Poster): a single-frame `_FLOATING` layer with
/// `assets/0.jpg` plus the blank `_BACKGROUND` layer, with a randomised poster
/// identifier in every place PosterBoard expects it.
enum PasscodePosterBuilder {
    struct File {
        let path: String
        let data: Data
    }

    struct Poster {
        let folderName: String
        let posterID: Int
        let files: [File]
    }

    /// Logical screen class of the known-good template. PosterBoard's CollectionsPoster
    /// extension accepts this descriptor on iPhone as well; the layers are resized to
    /// the view.
    static let templateScreen = "810w-1080h@2x~ipad"
    static let wallpaperName = "9183.Custom-\(templateScreen).wallpaper"
    static let backgroundCA = "9183.Custom_Background-\(templateScreen).ca"
    static let floatingCA = "9183.Custom_Floating-\(templateScreen).ca"

    /// NSKeyedArchiver payload from the template's `providerInfo.plist`
    /// (records the last configuration date key). Copied verbatim.
    static let providerInfoBase64 =
        "YnBsaXN0MDDUAQIDBAUGBwpYJHZlcnNpb25ZJGFyY2hpdmVyVCR0b3BYJG9iamVjdHMSAAGGoF8QD05TS2V5ZWRBcmNoaXZlctEICVRyb290gAGmCwwVFhogVSRudWxs0w0ODxASFFdOUy5rZXlzWk5TLm9iamVjdHNWJGNsYXNzoRGAAqETgAOABV8QHGtDb25maWd1cmF0aW9uTGFzdFVzZURhdGVLZXnSFw8YGVdOUy50aW1lI0HGwARI1HUUgATSGxwdHlokY2xhc3NuYW1lWCRjbGFzc2VzVk5TRGF0ZaIdH1hOU09iamVjdNIbHCEiXxATTlNNdXRhYmxlRGljdGlvbmFyeaMjJB9fEBNOU011dGFibGVEaWN0aW9uYXJ5XE5TRGljdGlvbmFyeQAIABEAGgAkACkAMgA3AEkATABRAFMAWgBgAGcAbwB6AIEAgwCFAIcAiQCLAKoArwC3AMAAwgDHANIA2wDiAOUA7gDzAQkBDQEjAAAAAAAAAgEAAAAAAAAAJQAAAAAAAAAAAAAAAAAAATA="

    /// - Parameters:
    ///   - jpegData: JPEG bytes of the rendered wallpaper (portrait, native pixels).
    ///   - pixelSize: Pixel dimensions of the rendered wallpaper.
    static func make(jpegData: Data, pixelSize: CGSize) -> Poster? {
        guard !jpegData.isEmpty else { return nil }
        let width = max(1, Int(pixelSize.width.rounded()))
        let height = max(1, Int(pixelSize.height.rounded()))
        guard width > 1, height > 1, let providerInfo = Data(base64Encoded: providerInfoBase64) else {
            return nil
        }
        let id = Int.random(in: 9999...99999)
        let contents = "versions/1/contents"
        let wallpaperDir = contents + "/" + wallpaperName
        let backgroundDir = wallpaperDir + "/" + backgroundCA
        let floatingDir = wallpaperDir + "/" + floatingCA

        var files: [File] = []
        files.append(File(path: "com.apple.posterkit.provider.descriptor.identifier",
                          data: Data("\(id)".utf8)))
        files.append(File(path: "com.apple.posterkit.role.identifier",
                          data: Data("PRPosterRoleLockScreen".utf8)))
        files.append(File(path: "providerInfo.plist", data: providerInfo))
        files.append(File(path: contents + "/com.apple.posterkit.provider.contents.userInfo",
                          data: Data(userInfo(id: id).utf8)))
        files.append(File(path: wallpaperDir + "/Wallpaper.plist",
                          data: Data(wallpaperPlist(id: id).utf8)))

        files.append(File(path: backgroundDir + "/index.xml",
                          data: Data(backgroundIndex(width: width, height: height).utf8)))
        files.append(File(path: backgroundDir + "/main.caml",
                          data: Data(backgroundCaml(width: width, height: height).utf8)))
        files.append(File(path: backgroundDir + "/assets/0.jpg", data: jpegData))

        files.append(File(path: floatingDir + "/index.xml", data: Data(floatingIndex.utf8)))
        files.append(File(path: floatingDir + "/main.caml", data: Data(floatingCaml.utf8)))

        return Poster(folderName: UUID().uuidString, posterID: id, files: files)
    }

    // MARK: - Plists

    private static func userInfo(id: Int) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>posterEnvironmentOverrides</key>
        \t<data>
        \te30=
        \t</data>
        \t<key>wallpaperRepresentingFileName</key>
        \t<string>\(wallpaperName)</string>
        \t<key>wallpaperRepresentingIdentifier</key>
        \t<integer>\(id)</integer>
        </dict>
        </plist>
        """
    }

    private static func wallpaperPlist(id: Int) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>appearanceAware</key>
        \t<true/>
        \t<key>assets</key>
        \t<dict>
        \t\t<key>lockAndHome</key>
        \t\t<dict>
        \t\t\t<key>default</key>
        \t\t\t<dict>
        \t\t\t\t<key>backgroundAnimationFileName</key>
        \t\t\t\t<string>\(backgroundCA)</string>
        \t\t\t\t<key>floatingAnimationFileNameKey</key>
        \t\t\t\t<string>\(floatingCA)</string>
        \t\t\t\t<key>identifier</key>
        \t\t\t\t<integer>\(id)</integer>
        \t\t\t\t<key>name</key>
        \t\t\t\t<string>Chip</string>
        \t\t\t\t<key>type</key>
        \t\t\t\t<string>LayeredAnimation</string>
        \t\t\t</dict>
        \t\t</dict>
        \t</dict>
        \t<key>contentVersion</key>
        \t<real>2.01</real>
        \t<key>family</key>
        \t<string>Chip</string>
        \t<key>identifier</key>
        \t<integer>\(id)</integer>
        \t<key>logicalScreenClass</key>
        \t<string>\(templateScreen)</string>
        \t<key>name</key>
        \t<string>Chip</string>
        \t<key>preferredProminentColor</key>
        \t<dict>
        \t\t<key>dark</key>
        \t\t<string>#00000</string>
        \t\t<key>default</key>
        \t\t<string>#FFFFFF</string>
        \t</dict>
        \t<key>version</key>
        \t<integer>1</integer>
        </dict>
        </plist>
        """
    }

    // MARK: - Core Animation layers

    /// index.xml for the image layer. Same keys as Pocket Poster's VideoHandler output,
    /// sized to the rendered wallpaper.
    static func backgroundIndex(width: Int, height: Int) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>assetManifest</key>
        \t<string>assetManifest.caml</string>
        \t<key>documentHeight</key>
        \t<real>\(height)</real>
        \t<key>documentResizesToView</key>
        \t<true/>
        \t<key>documentWidth</key>
        \t<real>\(width)</real>
        \t<key>dynamicGuidesEnabled</key>
        \t<true/>
        \t<key>geometryFlipped</key>
        \t<false/>
        \t<key>guidesEnabled</key>
        \t<true/>
        \t<key>interactiveMouseEventsEnabled</key>
        \t<true/>
        \t<key>interactiveShowsCursor</key>
        \t<true/>
        \t<key>interactiveTouchEventsEnabled</key>
        \t<false/>
        \t<key>loopEnd</key>
        \t<real>0.0</real>
        \t<key>loopStart</key>
        \t<real>0.0</real>
        \t<key>loopingEnabled</key>
        \t<false/>
        \t<key>multitouchDisablesMouse</key>
        \t<false/>
        \t<key>multitouchEnabled</key>
        \t<false/>
        \t<key>presentationMouseEventsEnabled</key>
        \t<true/>
        \t<key>presentationShowsCursor</key>
        \t<true/>
        \t<key>presentationTouchEventsEnabled</key>
        \t<false/>
        \t<key>rootDocument</key>
        \t<string>main.caml</string>
        \t<key>savesWindowFrame</key>
        \t<false/>
        \t<key>scalesToFitInPlayer</key>
        \t<true/>
        \t<key>showsTouches</key>
        \t<true/>
        \t<key>snappingEnabled</key>
        \t<true/>
        \t<key>timelineMarkers</key>
        \t<string>[(null)]</string>
        \t<key>touchesColor</key>
        \t<string>1 1 0 0.8</string>
        \t<key>unitsInPixelsInPlayer</key>
        \t<true/>
        </dict>
        </plist>
        """
    }

    /// Static (single image) variant of the template's `_FLOATING` layer.
    static func backgroundCaml(width: Int, height: Int) -> String {
        let cx = width / 2
        let cy = height / 2
        return """
        <?xml version="1.0" encoding="UTF-8"?>

        <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
        <CALayer allowsEdgeAntialiasing="1" allowsGroupOpacity="1" bounds="0 0 \(width) \(height)" contentsFormat="RGBA8" cornerCurve="circular" hidden="0" name="_FLOATING" position="\(cx) \(cy)">
        <sublayers>
        <CATransformLayer allowsEdgeAntialiasing="1" allowsGroupOpacity="1" allowsHitTesting="1" bounds="0 0 \(width) \(height)" contentsFormat="RGBA8" cornerCurve="circular" name="Chip" position="\(cx) \(cy)">
        <sublayers>
        <CALayer allowsEdgeAntialiasing="1" allowsGroupOpacity="1" bounds="0 0 \(width) \(height)" contentsFormat="RGBA8" cornerCurve="circular" name="CALayer1" position="\(cx) \(cy)">
        <contents type="CGImage" src="assets/0.jpg"/>
        </CALayer>
        </sublayers>
        </CATransformLayer>
        </sublayers>
        <states>
          <LKState name="Locked"><elements/></LKState>
          <LKState name="Unlock"><elements/></LKState>
          <LKState name="Sleep"><elements/></LKState>
        </states>
        <stateTransitions>
          <LKStateTransition fromState="*" toState="Unlock"><elements/></LKStateTransition>
          <LKStateTransition fromState="Unlock" toState="*"><elements/></LKStateTransition>
          <LKStateTransition fromState="*" toState="Locked"><elements/></LKStateTransition>
          <LKStateTransition fromState="Locked" toState="*"><elements/></LKStateTransition>
          <LKStateTransition fromState="*" toState="Sleep"><elements/></LKStateTransition>
          <LKStateTransition fromState="Sleep" toState="*"><elements/></LKStateTransition>
        </stateTransitions>
        </CALayer>
        </caml>
        """
    }

    /// index.xml of the blank template layer (verbatim from VideoCAML).
    static let floatingIndex = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
    \t<key>assetManifest</key>
    \t<string>assetManifest.caml</string>
    \t<key>documentHeight</key>
    \t<real>3176</real>
    \t<key>documentResizesToView</key>
    \t<false/>
    \t<key>documentWidth</key>
    \t<real>3176</real>
    \t<key>dynamicGuidesEnabled</key>
    \t<true/>
    \t<key>geometryFlipped</key>
    \t<false/>
    \t<key>guidesEnabled</key>
    \t<true/>
    \t<key>interactiveMouseEventsEnabled</key>
    \t<true/>
    \t<key>interactiveShowsCursor</key>
    \t<true/>
    \t<key>interactiveTouchEventsEnabled</key>
    \t<false/>
    \t<key>loopEnd</key>
    \t<real>0.0</real>
    \t<key>loopStart</key>
    \t<real>0.0</real>
    \t<key>loopingEnabled</key>
    \t<false/>
    \t<key>multitouchDisablesMouse</key>
    \t<false/>
    \t<key>multitouchEnabled</key>
    \t<false/>
    \t<key>presentationMouseEventsEnabled</key>
    \t<true/>
    \t<key>presentationShowsCursor</key>
    \t<true/>
    \t<key>presentationTouchEventsEnabled</key>
    \t<false/>
    \t<key>rootDocument</key>
    \t<string>main.caml</string>
    \t<key>savesWindowFrame</key>
    \t<false/>
    \t<key>scalesToFitInPlayer</key>
    \t<false/>
    \t<key>showsTouches</key>
    \t<true/>
    \t<key>snappingEnabled</key>
    \t<true/>
    \t<key>timelineMarkers</key>
    \t<string>[(null)]</string>
    \t<key>touchesColor</key>
    \t<string>1 1 0 0.8</string>
    \t<key>unitsInPixelsInPlayer</key>
    \t<true/>
    </dict>
    </plist>
    """

    /// main.caml of the blank template layer (verbatim from VideoCAML).
    static let floatingCaml = """
    <?xml version="1.0" encoding="UTF-8"?>

    <caml xmlns="http://www.apple.com/CoreAnimation/1.0">
      <CALayer allowsEdgeAntialiasing="1" allowsGroupOpacity="1" bounds="0 0 3176 3176" contentsFormat="RGBA8" cornerCurve="circular" hidden="0" name="_BACKGROUND" position="1588 1588">
        <sublayers>
          <CALayer allowsEdgeAntialiasing="1" allowsGroupOpacity="1" anchorPoint="0 0" bounds="0 0 0 0" contentsFormat="RGBA8" cornerCurve="circular" name="_CENTER_BACKGROUND" position="1588 1588"/>
        </sublayers>
        <states>
          <LKState name="Locked">
    \t<elements/>
          </LKState>
          <LKState name="Unlock">
    \t<elements/>
          </LKState>
          <LKState name="Sleep">
    \t<elements/>
          </LKState>
        </states>
        <stateTransitions>
          <LKStateTransition fromState="*" toState="Unlock">
    \t<elements/>
          </LKStateTransition>
          <LKStateTransition fromState="Unlock" toState="*">
    \t<elements/>
          </LKStateTransition>
          <LKStateTransition fromState="*" toState="Locked">
    \t<elements/>
          </LKStateTransition>
          <LKStateTransition fromState="Locked" toState="*">
    \t<elements/>
          </LKStateTransition>
          <LKStateTransition fromState="*" toState="Sleep">
    \t<elements/>
          </LKStateTransition>
          <LKStateTransition fromState="Sleep" toState="*">
    \t<elements/>
          </LKStateTransition>
        </stateTransitions>
      </CALayer>
    </caml>
    """
}
