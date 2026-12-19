import SwiftUI
import UIKit

/// Native canvas; the rendered image uses the same keypad-sized crop as export.
struct ThemeImageCanvas: View {
    let image: UIImage?
    @Binding var settings: PasscodePhotoSettings
    let beginEditing: () -> Void
    @State private var dragOrigin: CGSize?
    @State private var zoomOrigin: Double?
    @State private var angleOrigin: Double?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                } else {
                    Image(systemName: "photo.badge.plus").font(.largeTitle).foregroundStyle(.gray)
                }
                RoundedRectangle(cornerRadius: 8).stroke(.cyan, lineWidth: 2)
                VStack {
                    HStack { handle; Spacer(); Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.white).padding(5).background(.cyan, in: Circle()) }
                    Spacer()
                    HStack { handle; Spacer(); Image(systemName: "arrow.up.left.and.arrow.down.right").foregroundStyle(.white).padding(5).background(.cyan, in: Circle()) }
                }.padding(3).allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .gesture(DragGesture().onChanged { value in
                guard image != nil else { return }
                if dragOrigin == nil { beginEditing(); dragOrigin = CGSize(width: settings.offsetX, height: settings.offsetY) }
                let origin = dragOrigin ?? .zero
                settings.offsetX = min(0.5, max(-0.5, Double(origin.width + value.translation.width / geo.size.width)))
                settings.offsetY = min(0.5, max(-0.5, Double(origin.height + value.translation.height / geo.size.height)))
            }.onEnded { _ in dragOrigin = nil })
            .simultaneousGesture(MagnifyGesture().onChanged { value in
                guard image != nil else { return }
                if zoomOrigin == nil { beginEditing(); zoomOrigin = settings.zoom }
                settings.zoom = min(4, max(1, (zoomOrigin ?? 1) * Double(value.magnification)))
            }.onEnded { _ in zoomOrigin = nil })
            .simultaneousGesture(RotateGesture().onChanged { value in
                guard image != nil else { return }
                if angleOrigin == nil { beginEditing(); angleOrigin = settings.angle }
                settings.angle = min(180, max(-180, (angleOrigin ?? 0) + value.rotation.degrees))
            }.onEnded { _ in angleOrigin = nil })
        }.aspectRatio(image.map { $0.size.width / max($0.size.height, 1) } ?? 0.75, contentMode: .fit)
            .accessibilityLabel("Изображение: перетащи, увеличь двумя пальцами или поверни")
    }
    private var handle: some View { Circle().fill(.white).frame(width: 9, height: 9).overlay(Circle().stroke(.cyan, lineWidth: 2)) }
}
