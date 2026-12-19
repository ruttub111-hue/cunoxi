import SwiftUI
import UIKit
import Darwin

@main
struct TendiesStudioApp: App {
    var body: some Scene {
        WindowGroup { StudioHome().preferredColorScheme(.dark) }
    }
}

struct PhoneSpec: Identifiable {
    let name: String
    let ids: [String]
    let pixels: CGSize
    var id: String { name }
    static let models: [PhoneSpec] = [
        .init(name:"iPhone SE (2/3)", ids:["iPhone12,8","iPhone14,6"], pixels:.init(width:750,height:1334)),
        .init(name:"iPhone 12 / 12 Pro", ids:["iPhone13,2","iPhone13,3"], pixels:.init(width:1170,height:2532)),
        .init(name:"iPhone 13 / 13 Pro", ids:["iPhone14,5","iPhone14,2"], pixels:.init(width:1170,height:2532)),
        .init(name:"iPhone 14", ids:["iPhone14,7"], pixels:.init(width:1170,height:2532)),
        .init(name:"iPhone 14 Plus", ids:["iPhone14,8"], pixels:.init(width:1284,height:2778)),
        .init(name:"iPhone 14 Pro", ids:["iPhone15,2"], pixels:.init(width:1179,height:2556)),
        .init(name:"iPhone 14 Pro Max", ids:["iPhone15,3"], pixels:.init(width:1290,height:2796)),
        .init(name:"iPhone 15", ids:["iPhone15,4"], pixels:.init(width:1179,height:2556)),
        .init(name:"iPhone 15 Plus", ids:["iPhone15,5"], pixels:.init(width:1290,height:2796)),
        .init(name:"iPhone 15 Pro", ids:["iPhone16,1"], pixels:.init(width:1179,height:2556)),
        .init(name:"iPhone 15 Pro Max", ids:["iPhone16,2"], pixels:.init(width:1290,height:2796)),
        .init(name:"iPhone 16", ids:["iPhone17,3"], pixels:.init(width:1179,height:2556)),
        .init(name:"iPhone 16 Plus", ids:["iPhone17,4"], pixels:.init(width:1290,height:2796)),
        .init(name:"iPhone 16 Pro", ids:["iPhone17,1"], pixels:.init(width:1206,height:2622)),
        .init(name:"iPhone 16 Pro Max", ids:["iPhone17,2"], pixels:.init(width:1320,height:2868)),
        .init(name:"iPhone 16e", ids:["iPhone17,5"], pixels:.init(width:1170,height:2532))
    ]
    static let hardware: String = {
        if let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return model }
        var info = utsname()
        guard uname(&info) == 0 else { return "" }
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()
    static var detected: PhoneSpec? { models.first { $0.ids.contains(hardware) } }
    @MainActor static var actualName: String { detected?.name ?? UIDevice.current.model }
    static var isSimulator: Bool { ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] != nil }
}

enum Finish: String, CaseIterable, Identifiable {
    case midnight = "Midnight", silver = "Silver", blue = "Blue", purple = "Deep Purple", green = "Green", rose = "Pink"
    var id: String { rawValue }
    var colors: [Color] {
        switch self {
        case .midnight: return [Color(red:0.24,green:0.32,blue:0.40),Color(red:0.04,green:0.07,blue:0.11)]
        case .silver: return [Color(white:0.83),Color(white:0.45)]
        case .blue: return [Color(red:0.52,green:0.73,blue:0.92),Color(red:0.20,green:0.39,blue:0.67)]
        case .purple: return [Color(red:0.57,green:0.45,blue:0.63),Color(red:0.22,green:0.13,blue:0.29)]
        case .green: return [Color(red:0.50,green:0.73,blue:0.64),Color(red:0.16,green:0.35,blue:0.30)]
        case .rose: return [Color(red:0.94,green:0.68,blue:0.78),Color(red:0.65,green:0.34,blue:0.52)]
        }
    }
}

enum StudioStyle {
    static let card = Color(white:0.115)
    static let border = Color.white.opacity(0.095)
    static let blue = Color(red:0.03,green:0.57,blue:0.97)
}
struct StudioCard<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(spacing: 0) { content }
            .background(StudioStyle.card, in: RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(StudioStyle.border, lineWidth: 0.6) }
    }
}
struct StudioRow: View {
    let title: String
    var detail: String? = nil
    let icon: String
    var tint: Color = StudioStyle.blue
    var arrow: Bool = true
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size:15,weight:.semibold)).foregroundStyle(.white)
                .frame(width: 31, height: 31)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.subheadline.weight(.semibold))
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            if arrow { Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }.padding(.horizontal,14).padding(.vertical,13).frame(minHeight: 52).contentShape(Rectangle())
    }
}
struct StudioSection: View {
    let title: String
    var tag: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.subheadline.bold()).foregroundStyle(.secondary)
            Spacer()
            if let tag {
                Text(tag).font(.caption2.weight(.bold)).lineLimit(1).padding(.horizontal,10).padding(.vertical,5)
                    .background(Color.white.opacity(0.11), in: Capsule())
            }
        }.padding(.horizontal,4)
    }
}
struct PhoneArtwork: View {
    let finish: Finish
    let model: String
    private var lensCount: Int { model.contains("Pro") ? 3 : (model.contains("SE") ? 1 : 2) }
    var body: some View {
        ZStack {
            Ellipse().fill(Color(red:0.13,green:0.44,blue:1).opacity(0.16)).blur(radius:16)
                .frame(width:90,height:55).offset(y:30)
            RoundedRectangle(cornerRadius:13,style:.continuous).fill(.black)
                .overlay {
                    RoundedRectangle(cornerRadius:10,style:.continuous)
                        .fill(LinearGradient(colors:[Color(red:0.08,green:0.18,blue:0.50),.blue,.cyan.opacity(0.77),Color(red:0.79,green:0.83,blue:0.97)],startPoint:.topLeading,endPoint:.bottomTrailing))
                        .overlay {
                            Ellipse().fill(.white.opacity(0.24)).frame(width:37,height:71).rotationEffect(.degrees(29))
                                .offset(x:9,y:18).blur(radius:6)
                        }
                        .clipShape(RoundedRectangle(cornerRadius:10,style:.continuous)).padding(3)
                }.overlay(alignment:.top) {
                    Capsule().fill(.black.opacity(0.93)).frame(width:14,height:4).padding(.top,7)
                }.overlay {
                    RoundedRectangle(cornerRadius:13,style:.continuous).strokeBorder(.white.opacity(0.29),lineWidth:1)
                }.frame(width:43,height:86).rotationEffect(.degrees(9)).offset(x:16,y:-6)
            RoundedRectangle(cornerRadius:13,style:.continuous)
                .fill(LinearGradient(colors:finish.colors,startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay {
                    RoundedRectangle(cornerRadius:13,style:.continuous)
                        .fill(.linearGradient(colors:[.white.opacity(0.13),.clear,.black.opacity(0.25)],startPoint:.topLeading,endPoint:.bottomTrailing))
                }
                .overlay(alignment:.topLeading) {
                    ZStack {
                        RoundedRectangle(cornerRadius:6,style:.continuous)
                            .fill(Color.black.opacity(0.27))
                            .overlay { RoundedRectangle(cornerRadius:6).strokeBorder(.white.opacity(0.11),lineWidth:0.7) }
                        ForEach(0..<lensCount,id:\.self) { i in
                            Circle().fill(Color(red:0.01,green:0.02,blue:0.045))
                                .overlay { Circle().strokeBorder(.white.opacity(0.34),lineWidth:0.7) }
                                .overlay(alignment:.topLeading) {
                                    Circle().fill(Color(red:0.27,green:0.52,blue:0.92).opacity(0.79)).frame(width:2,height:2).padding(2)
                                }
                                .frame(width:8,height:8)
                                .offset(x:i==1 ? 4 : -4,y:i==0 ? -5 : (i==1 ? 2 : 5))
                        }
                    }.frame(width:22,height:24).padding(4)
                }
                .overlay { Image(systemName:"sparkle").font(.system(size:12)).foregroundStyle(.white.opacity(0.30)) }
                .overlay {
                    RoundedRectangle(cornerRadius:13,style:.continuous)
                        .strokeBorder(.linearGradient(colors:[.white.opacity(0.52),.white.opacity(0.14),.black.opacity(0.42)],
                                                      startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
                }.frame(width:49,height:94)
                .shadow(color:.black.opacity(0.69),radius:7,x:2,y:5)
                .rotationEffect(.degrees(-11)).offset(x:-11,y:3)
        }.frame(width:89,height:103).accessibilityHidden(true)
    }
}

@MainActor
struct StudioHome: View {
    @AppStorage("studio.device.preview") private var model = "auto"
    @AppStorage("studio.device.finish") private var finish = Finish.midnight.rawValue
    @State private var phoneSheet = false
    @State private var theme = ThemeDraft()
    @State private var wallpaper = WallpaperDraft()
    private var selected: PhoneSpec? { PhoneSpec.models.first { $0.name == model } }
    private var previewName: String { selected?.name ?? PhoneSpec.actualName }
    private var previewPixels: CGSize { selected?.pixels ?? UIScreen.main.nativeBounds.size }
    private var tint: Finish { Finish(rawValue: finish) ?? .midnight }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    StudioMasthead()
                    StudioPhoneHero(actual:PhoneSpec.actualName,
                                    hardware:PhoneSpec.detected == nil && !PhoneSpec.hardware.isEmpty ? PhoneSpec.hardware : nil,
                                    os:"iOS \(UIDevice.current.systemVersion)",simulator:PhoneSpec.isSimulator,
                                    preview:selected?.name,finish:tint,onEdit:{ phoneSheet=true })
                    VStack(alignment:.leading,spacing:8) {
                        StudioSection(title:"Оформление")
                        StudioCard {
                            NavigationLink {
                                WallpaperStudio(draft:$wallpaper,model:previewName,pixels:previewPixels).toolbar(.visible,for:.navigationBar)
                            } label: {
                                StudioMenuRow(symbol:.wallpaper,title:"Кастомные обои",subtitle:"Кадрируй фото под экран iPhone")
                            }.buttonStyle(StudioPress())
                            Divider().padding(.leading,72).padding(.trailing,14)
                            NavigationLink {
                                PasscodeStudio(draft:$theme,model:previewName).toolbar(.visible,for:.navigationBar)
                            } label: {
                                StudioMenuRow(symbol:.keypad,title:"Код-пароль",subtitle:"Фото, цифры и дизайн десяти кружков")
                            }.buttonStyle(StudioPress())
                        }
                    }
                    Label("Системный код-пароль не меняется",systemImage:"lock.circle")
                        .font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal,4)
                }
                .padding(.horizontal,16).padding(.top,13).padding(.bottom,26)
                .frame(maxWidth:510).frame(maxWidth:.infinity,alignment:.center)
            }
            .background {
                RadialGradient(colors:[Color(red:0.065,green:0.071,blue:0.12),.black],center:.topTrailing,startRadius:5,endRadius:410)
                    .ignoresSafeArea()
            }
            .toolbar(.hidden,for:.navigationBar)
            .sheet(isPresented:$phoneSheet) {
                NavigationStack {
                    Form {
                        Section("Модель для предпросмотра") {
                            Picker("Модель",selection:$model) {
                                Text("Авто · \(PhoneSpec.actualName)").tag("auto")
                                ForEach(PhoneSpec.models) { Text($0.name).tag($0.name) }
                            }
                        }
                        Section("Цвет корпуса в превью") {
                            ForEach(Finish.allCases) { f in
                                Button {
                                    finish=f.rawValue
                                } label: {
                                    HStack {
                                        Circle().fill(LinearGradient(colors:f.colors,startPoint:.topLeading,endPoint:.bottomTrailing))
                                            .overlay { Circle().strokeBorder(.white.opacity(0.23),lineWidth:1) }.frame(width:22,height:22)
                                        Text(f.rawValue).foregroundStyle(.primary)
                                        Spacer()
                                        if finish==f.rawValue { Image(systemName:"checkmark.circle.fill").foregroundStyle(StudioStyle.blue) }
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityAddTraits(finish==f.rawValue ? .isSelected : [])
                            }
                            Text("iOS не сообщает приложению цвет корпуса. Эта настройка меняет только иллюстрацию.")
                        }
                    }.navigationTitle("Цвет и модель").navigationBarTitleDisplayMode(.inline).toolbar {
                        ToolbarItem(placement:.confirmationAction) { Button("Готово") { phoneSheet = false } }
                    }
                }.presentationDetents([.medium,.large])
            }
        }.tint(StudioStyle.blue)
    }
}

