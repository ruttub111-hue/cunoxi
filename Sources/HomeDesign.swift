import SwiftUI

enum StudioSymbol {
    case brand, wallpaper, keypad, device
    var colors: [Color] {
        switch self {
        case .brand: return [Color(red:0.14,green:0.52,blue:0.99),Color(red:0.16,green:0.17,blue:0.51)]
        case .wallpaper: return [Color(red:0.06,green:0.74,blue:0.98),Color(red:0.04,green:0.35,blue:0.75)]
        case .keypad: return [Color(red:0.62,green:0.35,blue:0.97),Color(red:0.32,green:0.17,blue:0.66)]
        case .device: return [Color(red:0.35,green:0.63,blue:0.97),Color(red:0.17,green:0.24,blue:0.63)]
        }
    }
}

struct StudioGlyph: View {
    let kind: StudioSymbol
    var size: CGFloat = 44
    var body: some View {
        let corner = size*0.275
        RoundedRectangle(cornerRadius:corner,style:.continuous)
            .fill(LinearGradient(colors:kind.colors,startPoint:.topLeading,endPoint:.bottomTrailing))
            .overlay {
                RoundedRectangle(cornerRadius:corner,style:.continuous)
                    .fill(.linearGradient(colors:[.white.opacity(0.26),.clear,.black.opacity(0.21)],startPoint:.top,endPoint:.bottom))
            }
            .overlay {
                RoundedRectangle(cornerRadius:corner,style:.continuous).strokeBorder(.white.opacity(0.21),lineWidth:1)
            }
            .overlay {
                Canvas { g,bounds in
                    let s=min(bounds.width,bounds.height)
                    let origin=CGPoint(x:(bounds.width-s)/2,y:(bounds.height-s)/2)
                    func p(_ x:CGFloat,_ y:CGFloat)->CGPoint { CGPoint(x:origin.x+x*s,y:origin.y+y*s) }
                    func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect {
                        CGRect(origin:p(x,y),size:CGSize(width:w*s,height:h*s))
                    }
                    func line(_ points:[CGPoint],_ weight:CGFloat=0.035,_ opacity:Double=0.92) {
                        guard let start=points.first else { return }
                        var path=Path()
                        path.move(to:start)
                        for point in points.dropFirst() { path.addLine(to:point) }
                        g.stroke(path,with:.color(.white.opacity(opacity)),
                                 style:StrokeStyle(lineWidth:weight*s,lineCap:.round,lineJoin:.round))
                    }
                    switch kind {
                    case .brand:
                        let mark=Path(roundedRect:rect(0.20,0.22,0.60,0.56),cornerRadius:s*0.15)
                        g.stroke(mark,with:.color(.white.opacity(0.39)),lineWidth:s*0.023)
                        for i in 0..<4 {
                            let x:CGFloat=i.isMultiple(of:2) ? 0.39 : 0.61, y:CGFloat=i<2 ? 0.39 : 0.61
                            let tile=Path(roundedRect:rect(x-0.073,y-0.073,0.146,0.146),cornerRadius:s*0.035)
                            g.fill(tile,with:.color(i == 1 ? Color(red:0.58,green:0.87,blue:1) : .white))
                        }
                    case .wallpaper:
                        let border=Path(roundedRect:rect(0.205,0.26,0.59,0.48),cornerRadius:s*0.087)
                        g.stroke(border,with:.color(.white.opacity(0.88)),lineWidth:s*0.038)
                        g.fill(Path(ellipseIn:rect(0.55,0.34,0.115,0.115)),with:.color(.white))
                        line([p(0.22,0.65),p(0.43,0.46),p(0.59,0.61),p(0.68,0.53),p(0.79,0.63)],0.033)
                    case .keypad:
                        for i in 0..<10 {
                            let x:CGFloat=i==9 ? 0.5 : 0.307+CGFloat(i%3)*0.193
                            let y:CGFloat=0.27+CGFloat(i/3)*0.153
                            let dot=Path(ellipseIn:rect(x-0.045,y-0.045,0.09,0.09))
                            g.fill(dot,with:.color(i == 4 ? .white : .white.opacity(0.78)))
                        }
                    case .device:
                        let front=Path(roundedRect:rect(0.29,0.17,0.43,0.66),cornerRadius:s*0.105)
                        g.stroke(front,with:.color(.white.opacity(0.9)),lineWidth:s*0.036)
                        line([p(0.455,0.25),p(0.555,0.25)],0.027)
                        line([p(0.457,0.74),p(0.552,0.74)],0.025,0.48)
                        g.fill(Path(ellipseIn:rect(0.44,0.45,0.13,0.13)),with:.color(.white.opacity(0.72)))
                    }
                }
            }
            .shadow(color:kind.colors[0].opacity(0.24),radius:size*0.13,x:0,y:size*0.07)
            .frame(width:size,height:size)
            .accessibilityHidden(true)
    }
}

struct StudioMasthead: View {
    var body: some View {
        HStack(spacing:11) {
            StudioGlyph(kind:.brand,size:42)
            VStack(alignment:.leading,spacing:2) {
                Text("Tendies Studio").font(.title3.weight(.bold)).tracking(-0.45)
                Text("ОФОРМЛЕНИЕ iPHONE")
                    .font(.system(.caption2,design:.monospaced).weight(.semibold))
                    .tracking(1.0).foregroundStyle(Color(red:0.57,green:0.64,blue:0.76))
            }
            Spacer(minLength:0)
        }
        .padding(.horizontal,2)
        .accessibilityElement(children:.combine)
    }
}

struct StudioPhoneHero: View {
    let actual: String
    let hardware: String?
    let os: String
    let simulator: Bool
    let preview: String?
    let finish: Finish
    let onEdit: ()->Void
    private var chrome: some ShapeStyle {
        LinearGradient(colors:[Color(red:0.10,green:0.12,blue:0.18),Color(red:0.073,green:0.078,blue:0.100),Color(white:0.071)],
                       startPoint:.topTrailing,endPoint:.bottomLeading)
    }
    var body: some View {
        VStack(spacing:0) {
            HStack(alignment:.center,spacing:16) {
                PhoneArtwork(finish:finish,model:preview ?? actual)
                    .scaleEffect(1.06)
                    .frame(width:91,height:126)
                VStack(alignment:.leading,spacing:5) {
                    HStack(spacing:5) {
                        Circle().fill(Color(red:0.43,green:0.72,blue:1)).frame(width:5,height:5)
                        Text(simulator ? "СИМУЛЯТОР" : "ЭТОТ IPHONE")
                            .font(.system(.caption2,design:.monospaced).weight(.semibold)).tracking(0.8)
                    }.foregroundStyle(Color(red:0.64,green:0.78,blue:0.98))
                    Text(actual).font(.system(.title2,design:.default).weight(.bold)).tracking(-0.55)
                        .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    Text(os).font(.subheadline).foregroundStyle(.secondary)
                    if let hardware { Text(hardware).font(.caption2.monospaced()).foregroundStyle(.tertiary) }
                }
                Spacer(minLength:0)
            }.padding(.horizontal,17).padding(.top,13).padding(.bottom,5)
            HStack(spacing:8) {
                Circle().fill(LinearGradient(colors:finish.colors,startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay { Circle().strokeBorder(.white.opacity(0.33),lineWidth:1) }.frame(width:11,height:11)
                Text(preview.map { "Превью: \($0) · \(finish.rawValue)" } ?? "Цвет превью: \(finish.rawValue)")
                    .font(.caption.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            }.padding(.horizontal,10).padding(.vertical,6)
                .background(.black.opacity(0.30),in:Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.09),lineWidth:1) }
                .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,17).padding(.bottom,16)
            Rectangle().fill(.white.opacity(0.08)).frame(height:1).padding(.horizontal,16)
            Button(action:onEdit) {
                HStack(spacing:11) {
                    StudioGlyph(kind:.device,size:30)
                    Text("Сменить цвет и модель").font(.subheadline.weight(.semibold))
                    Spacer(minLength:6)
                    Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }.frame(minHeight:49).padding(.horizontal,16).contentShape(Rectangle())
            }.buttonStyle(StudioPress())
        }.background {
            RoundedRectangle(cornerRadius:27,style:.continuous).fill(chrome)
                .overlay {
                    RoundedRectangle(cornerRadius:27,style:.continuous)
                        .fill(.radialGradient(colors:[Color(red:0.11,green:0.31,blue:0.72).opacity(0.31),.clear],center:.topLeading,startRadius:5,endRadius:200))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius:27,style:.continuous)
                .strokeBorder(.linearGradient(colors:[.white.opacity(0.24),.white.opacity(0.07)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
                .allowsHitTesting(false)
        }
    }
}

struct StudioPress: ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.77 : 1)
            .animation(.easeOut(duration:0.14),value:configuration.isPressed)
    }
}

struct StudioMenuRow: View {
    let symbol: StudioSymbol
    let title: String
    let subtitle: String
    var body: some View {
        HStack(spacing:13) {
            StudioGlyph(kind:symbol,size:45)
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:4)
            Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }.padding(.horizontal,14).padding(.vertical,12)
            .frame(maxWidth:.infinity,minHeight:63,alignment:.leading)
            .contentShape(Rectangle())
    }
}

