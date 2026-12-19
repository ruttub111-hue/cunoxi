import SwiftUI
import UIKit

struct ForgeMark: View {
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: geo.size.height * 0.18) {
                ForEach(0..<3) { index in
                    ZStack(alignment: index == 1 ? .leading : .trailing) {
                        Capsule().fill(.white.opacity(0.65)).frame(height: geo.size.height * 0.08)
                        Circle().fill(.white).frame(width: geo.size.height * 0.21, height: geo.size.height * 0.21)
                    }.frame(height: geo.size.height * 0.21)
                }
            }
        }.accessibilityHidden(true)
    }
}

struct ForgePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.white)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension View {
    func forgeSurface(radius: CGFloat = 24) -> some View {
        self.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.14).opacity(0.96), Color(white: 0.075).opacity(0.96)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }.overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1)
        }
    }
}

struct ForgeDeviceHero: View {
    let model: String
    @AppStorage("device.photo.revision") private var revision = 0
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                RadialGradient(colors: [Color(white: 0.22), .black], center: .topTrailing, startRadius: 5, endRadius: 320)
                if let image = DevicePortraitStore.image(for: model) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: geo.size.width * 0.94, height: 360)
                        .rotationEffect(.degrees(-18)).offset(x: geo.size.width * 0.22, y: 70)
                } else {
                    Image(systemName: "iphone.gen3").font(.system(size: 160, weight: .ultraLight))
                        .foregroundStyle(.white.opacity(0.25)).frame(maxWidth: .infinity).offset(x: 50, y: 45)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                HStack(spacing: 6) {
                    Image(systemName: "iphone").font(.system(size: 10))
                    Text("Цвет и модель").font(.system(size: 11, weight: .medium))
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                }.foregroundStyle(.white.opacity(0.7)).padding(16)
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }.frame(height: 204).id(revision)
            .accessibilityLabel("Изменить цвет и модель. \(model)")
    }
}

struct ForgeWallpaperTile: View {
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                Image("ForgeBlue").resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 21))
                    Spacer()
                    HStack(alignment: .bottom) {
                        Text("Обои\n.tendies").font(.system(size: 21, weight: .semibold)).tracking(-0.5)
                        Spacer(minLength: 3)
                        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                    }
                }.padding(18).foregroundStyle(.white)
            }.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}


struct CreatorBadge: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "paperplane.fill").font(.system(size: 12, weight: .semibold))
            Text("by tg @velykodnna").font(.system(size: 12, weight: .bold, design: .rounded)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13).padding(.vertical, 10)
        .background(LinearGradient(colors: [Color(red: 0.02, green: 0.59, blue: 1), Color(red: 0.02, green: 0.43, blue: 0.93)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.13), lineWidth: 1))
        .shadow(color: .blue.opacity(0.22), radius: 12, y: 3)
        .accessibilityLabel("by tg @velykodnna")
    }
}
