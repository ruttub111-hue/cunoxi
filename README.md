# Tendies Studio

SwiftUI iOS app for inspecting an existing `.tendies` package, previewing a wallpaper in a simulated iPhone lock-screen/AOD frame, adjusting a selected photo layer, and exporting the edited archive.

## Features in this build
- Liquid-glass inspired dark interface.
- Import a photo from Photos.
- Live preview with rotation, scale, X/Y position, brightness, contrast and blur controls.
- Simulated lock-screen clock and dimmed Always-On Display preview.
- Open an existing `.tendies` ZIP package, select one of its PNG assets, apply the edited photo to that layer, and export the archive.

## Important limitations
- The AOD screen is an in-app visual simulation. An ordinary third-party app cannot force the iPhone's real system Always-On Display on or control the system lock screen.
- This build edits PNG assets inside an existing `.tendies` package. It does not create new PosterKit/CAML animation graphs from scratch, generate depth segmentation, or guarantee that arbitrary edits are accepted by PostBoard. Test exported packages in PostBoard.
- The app requires iOS 17 or later and Xcode to build. ZIPFoundation is resolved from Swift Package Manager.

## Build
Open `TendiesStudio.xcodeproj` in Xcode, resolve package dependencies, select an iPhone destination, then build. The GitHub Actions workflow builds an unsigned IPA artifact; it must be signed through a legitimate Apple provisioning/sideloading workflow before installation.
