import SwiftUI

// Original scalable paths for the selected icon family 08: white contours + cobalt details.
enum ForgeActionKind: String, CaseIterable {
    case wallpaperCatalog, createWallpaper, importWallpaper, resetCollections, deleteWallpapers
    case passcodeCatalog, importPasscode, loadPasscode, addPhoto, keypad
}

struct ForgeActionIcon: View {
    let kind: ForgeActionKind
    var body: some View {
        ForgeActionGlyph(kind: kind).padding(5).frame(width: 34, height: 34)
            .background(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.065)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.1), lineWidth: 0.8))
            .accessibilityHidden(true)
    }
}

struct ForgeActionGlyph: View {
    let kind: ForgeActionKind
    var body: some View {
        Canvas { original, size in
            var c = original
            c.scaleBy(x: size.width / 32, y: size.height / 32)
            let white = Color(white: 0.93)
            let blue = Color(red: 0.12, green: 0.58, blue: 1)
            let style = StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            func line(_ points: [CGPoint], _ color: Color = Color(white: 0.93)) {
                guard let first = points.first else { return }
                var p = Path(); p.move(to: first)
                for point in points.dropFirst() { p.addLine(to: point) }
                c.stroke(p, with: .color(color), style: style)
            }
            func round(_ rect: CGRect, radius: CGFloat = 2.5, color: Color = Color(white: 0.93)) {
                c.stroke(Path(roundedRect: rect, cornerSize: CGSize(width: radius, height: radius)), with: .color(color), style: style)
            }
            func dot(_ x: CGFloat, _ y: CGFloat, radius: CGFloat = 1.4, color: Color = Color(white: 0.93)) {
                c.fill(Path(ellipseIn: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2)), with: .color(color))
            }
            func photo(_ x: CGFloat, _ y: CGFloat, width: CGFloat = 22, height: CGFloat = 19, accent: Bool = false) {
                round(CGRect(x: x, y: y, width: width, height: height))
                dot(x+width*0.72, y+height*0.28)
                line([CGPoint(x: x+3,y: y+height-4),CGPoint(x: x+width*0.4,y: y+height*0.48),CGPoint(x: x+width*0.6,y: y+height*0.7),CGPoint(x: x+width-3,y: y+height*0.43)], accent ? blue : white)
            }
            func downArrow() {
                line([CGPoint(x:16,y:3),CGPoint(x:16,y:14)],blue)
                line([CGPoint(x:11,y:10),CGPoint(x:16,y:15),CGPoint(x:21,y:10)],blue)
            }
            func lock(_ x: CGFloat, _ y: CGFloat, accent: Bool) {
                let color = accent ? blue : white
                round(CGRect(x:x,y:y+7,width:14,height:12),color:color)
                var p=Path();p.move(to:CGPoint(x:x+3,y:y+7));p.addLine(to:CGPoint(x:x+3,y:y+4))
                p.addCurve(to:CGPoint(x:x+11,y:y+4),control1:CGPoint(x:x+3,y:y-2),control2:CGPoint(x:x+11,y:y-2))
                p.addLine(to:CGPoint(x:x+11,y:y+7));c.stroke(p,with:.color(color),style:style)
                dot(x+7,y+12,radius:1.1,color:color)
                line([CGPoint(x:x+7,y:y+12),CGPoint(x:x+7,y:y+15)],color)
            }
            switch kind {
            case .wallpaperCatalog:
                round(CGRect(x:9,y:2,width:20,height:19))
                round(CGRect(x:6,y:6,width:20,height:19))
                photo(3,10,width:20,height:19,accent:true)
            case .createWallpaper:
                photo(3,4,width:22,height:20)
                line([CGPoint(x:16,y:27),CGPoint(x:26,y:17),CGPoint(x:29,y:20),CGPoint(x:19,y:30),CGPoint(x:16,y:30),CGPoint(x:16,y:27)],blue)
                line([CGPoint(x:24,y:19),CGPoint(x:27,y:22)],blue)
            case .importWallpaper:
                downArrow()
                line([CGPoint(x:7,y:17),CGPoint(x:3,y:17),CGPoint(x:6,y:29),CGPoint(x:26,y:29),CGPoint(x:29,y:17),CGPoint(x:25,y:17)])
                line([CGPoint(x:8,y:22),CGPoint(x:24,y:22)])
            case .resetCollections:
                line([CGPoint(x:4,y:17),CGPoint(x:16,y:23),CGPoint(x:28,y:17)])
                line([CGPoint(x:4,y:22),CGPoint(x:16,y:28),CGPoint(x:28,y:22)])
                var p=Path();p.move(to:CGPoint(x:6,y:11));p.addCurve(to:CGPoint(x:26,y:10),control1:CGPoint(x:7,y:-1),control2:CGPoint(x:24,y:-1))
                c.stroke(p,with:.color(blue),style:style)
                line([CGPoint(x:22,y:7),CGPoint(x:26,y:11),CGPoint(x:29,y:6)],blue)
            case .deleteWallpapers:
                round(CGRect(x:7,y:10,width:18,height:20))
                line([CGPoint(x:4,y:7),CGPoint(x:28,y:7)])
                round(CGRect(x:12,y:2,width:8,height:5),radius:1.5)
                var triangle=Path();triangle.move(to:CGPoint(x:11,y:25));triangle.addLine(to:CGPoint(x:16,y:15));triangle.addLine(to:CGPoint(x:21,y:25));triangle.closeSubpath()
                c.fill(triangle,with:.color(blue))
            case .passcodeCatalog:
                round(CGRect(x:10,y:2,width:19,height:23));round(CGRect(x:6,y:6,width:19,height:23))
                lock(3,10,accent:true)
            case .importPasscode:
                downArrow();lock(9,12,accent:false)
                line([CGPoint(x:9,y:19),CGPoint(x:23,y:19)],blue)
            case .loadPasscode:
                round(CGRect(x:4,y:2,width:17,height:28),radius:3)
                line([CGPoint(x:10,y:6),CGPoint(x:15,y:6)])
                line([CGPoint(x:14,y:17),CGPoint(x:29,y:17)],blue)
                line([CGPoint(x:24,y:12),CGPoint(x:29,y:17),CGPoint(x:24,y:22)],blue)
            case .addPhoto:
                photo(3,4,width:23,height:20)
                c.fill(Path(ellipseIn:CGRect(x:18,y:19,width:13,height:13)),with:.color(Color(white:0.1)))
                c.stroke(Path(ellipseIn:CGRect(x:19,y:20,width:11,height:11)),with:.color(blue),style:style)
                line([CGPoint(x:24.5,y:22.5),CGPoint(x:24.5,y:28.5)],blue)
                line([CGPoint(x:21.5,y:25.5),CGPoint(x:27.5,y:25.5)],blue)
            case .keypad:
                for row in 0..<3 {
                    for column in 0..<3 {
                        let rect=CGRect(x:CGFloat(column)*9+4,y:CGFloat(row)*8+2,width:5,height:5)
                        let color = row == 1 && column == 2 ? blue : white
                        c.stroke(Path(ellipseIn:rect),with:.color(color),style:StrokeStyle(lineWidth:1.6))
                    }
                }
                c.stroke(Path(ellipseIn:CGRect(x:13,y:26,width:5,height:5)),with:.color(white),style:StrokeStyle(lineWidth:1.6))
            }
        }.accessibilityHidden(true)
    }
}
