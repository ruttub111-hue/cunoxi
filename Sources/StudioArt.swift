import SwiftUI
import UIKit
import PhotosUI
import ImageIO

enum DigitLanguage: String, CaseIterable, Identifiable {
    case ru = "Русский (RU)", en = "English (EN)", numbers = "Только цифры"
    var id: String { rawValue }
    func letters(_ n: Int) -> String {
        switch self {
        case .ru: return ["+","","АБВГ","ДЕЖЗ","ИЙКЛ","МНОП","РСТУ","ФХЦЧ","ШЩЪЫ","ЬЭЮЯ"][n]
        case .en: return ["+","","ABC","DEF","GHI","JKL","MNO","PQRS","TUV","WXYZ"][n]
        case .numbers: return ""
        }
    }
}

struct ThemeDraft {
    var image: UIImage?
    var tiles: [Int:UIImage] = [:]
    var pose = PhotoPose()
    var language: DigitLanguage = .ru
    var fontBold = false
    var showDigits = true
    var dim = 0.26
    var custom = false
    var width = "1080"
    var height = "1368"
}
struct WallpaperDraft {
    var image: UIImage?
    var pose = PhotoPose()
    var shade = 0.0
}
enum StudioArt {
    static let digits = [1,2,3,4,5,6,7,8,9,0]
    static func circles(_ s: CGSize) -> [CGRect] {
        let d = min(s.width/3.52,s.height/4.83)
        let step = d * 1.18
        let cx = s.width/2
        let top = (s.height - (d+3*step))/2+d/2
        return digits.enumerated().map { i,n in
            let col = n == 0 ? 1 : i%3
            return CGRect(x:cx + CGFloat(col-1)*step-d/2,y:top+CGFloat(i/3)*step-d/2,width:d,height:d)
        }
    }
    static func photo(_ image: UIImage, in c: GraphicsContext, rect: CGRect, pose: PhotoPose) {
        var g = c
        g.clip(to: Path(rect))
        let p = StudioMath.place(imageWidth: Double(image.size.width), imageHeight: Double(image.size.height),
                                  width:Double(rect.width),height:Double(rect.height),pose:pose)
        g.translateBy(x:rect.midX+CGFloat(p.x),y:rect.midY+CGFloat(p.y))
        g.rotate(by:.degrees(Double(pose.turns)*90))
        g.draw(Image(uiImage:image), in:CGRect(x:-p.width/2,y:-p.height/2,width:p.width,height:p.height))
    }
    static func load(_ item: PhotosPickerItem) async throws -> UIImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3500,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let data = try await item.loadTransferable(type:Data.self),
              let src = CGImageSourceCreateWithData(data as CFData,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary) else { throw PhotoIssue.unreadable }
        return UIImage(cgImage:image)
    }
    enum PhotoIssue: Error { case unreadable }
}

struct KeyArt: View {
    let draft: ThemeDraft
    var editing = false
    var selection: Int? = nil
    var watermark = false
    var body: some View {
        Canvas { context,size in
            let rect = CGRect(origin:.zero,size:size)
            let boxes = StudioArt.circles(size)
            context.fill(Path(rect), with:.color(.black))
            if editing, let image = draft.image {
                StudioArt.photo(image,in:context,rect:rect,pose:draft.pose)
                context.fill(Path(rect),with:.color(.black.opacity(0.52)))
            }
            for (i,n) in StudioArt.digits.enumerated() {
                let box = boxes[i], circle = Path(ellipseIn:box)
                if let tile = draft.tiles[n] {
                    var g = context
                    g.clip(to:circle)
                    StudioArt.photo(tile,in:g,rect:box,pose:PhotoPose())
                } else if let image = draft.image {
                    var g = context
                    g.clip(to:circle)
                    StudioArt.photo(image,in:g,rect:rect,pose:draft.pose)
                } else {
                    context.fill(circle,with:.color(Color(white:0.21)))
                }
                if draft.image != nil || draft.tiles[n] != nil {
                    context.fill(circle,with:.color(.black.opacity(draft.dim)))
                }
                context.stroke(circle,with:.color(selection == n ? StudioStyle.blue : Color.white.opacity(0.18)),
                               lineWidth:selection == n ? max(1.5,size.width/185) : max(0.6,size.width/400))
                if draft.showDigits {
                    let letters = draft.language.letters(n)
                    let number = Text(String(n)).font(.system(size:box.width*0.43,weight:draft.fontBold ? .bold : .medium))
                        .foregroundColor(.white)
                    context.draw(number,at:CGPoint(x:box.midX,y:box.midY-(letters.isEmpty ? 0 : box.height*0.095)))
                    if !letters.isEmpty {
                        let word = Text(letters).font(.system(size:box.width*0.141,weight:draft.fontBold ? .bold : .medium))
                            .foregroundColor(.white.opacity(0.89))
                        context.draw(word,at:CGPoint(x:box.midX,y:box.midY+box.height*0.241))
                    }
                } else if draft.image == nil && draft.tiles[n] == nil && !watermark {
                    context.draw(Text("+").font(.system(size:box.width*0.41,weight:.semibold)).foregroundColor(.white.opacity(0.50)),at:CGPoint(x:box.midX,y:box.midY))
                }
            }
            if editing {
                let border = rect.insetBy(dx:4,dy:4)
                context.stroke(Path(roundedRect:border,cornerRadius:11),with:.color(StudioStyle.blue),style:StrokeStyle(lineWidth:1.55,dash:[5,3]))
                for x in [border.minX+5,border.maxX-5] {
                    for y in [border.minY+5,border.maxY-5] {
                        context.fill(Path(ellipseIn:CGRect(x:x-3,y:y-3,width:6,height:6)),with:.color(.white))
                    }
                }
            }
            if watermark {
                context.draw(Text("ДИЗАЙН-МАКЕТ").font(.system(size:max(10,size.width/39),weight:.semibold,design:.monospaced))
                    .foregroundColor(.white.opacity(0.62)),at:CGPoint(x:size.width/2,y:size.height*0.966))
            }
        }.accessibilityLabel("Макет сетки. Не принимает код-пароль.")
    }
}
struct WallpaperArt: View {
    let draft: WallpaperDraft
    var body: some View {
        Canvas { context,size in
            let rect = CGRect(origin:.zero,size:size)
            if let image = draft.image {
                StudioArt.photo(image,in:context,rect:rect,pose:draft.pose)
            } else {
                context.fill(Path(rect),with:.linearGradient(Gradient(colors:[Color(red:0.05,green:0.08,blue:0.24),.indigo,.blue,.cyan]),
                                                            startPoint:.zero,endPoint:CGPoint(x:size.width,y:size.height)))
                let circle = CGRect(x:size.width*0.09,y:size.height*0.15,width:size.width*0.86,height:size.width*0.86)
                context.fill(Path(ellipseIn:circle),with:.radialGradient(
                    Gradient(colors:[.white.opacity(0.69),.cyan.opacity(0.28),.clear]),
                    center:CGPoint(x:circle.midX,y:circle.midY),startRadius:0,endRadius:circle.width*0.5))
            }
            context.fill(Path(rect),with:.color(.black.opacity(draft.shade)))
        }.accessibilityLabel("Предпросмотр обоев")
    }
}
struct ShareDocument: Identifiable {
    let id = UUID()
    let url: URL
}
struct StudioShare: UIViewControllerRepresentable {
    let item: ShareDocument
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[item.url],applicationActivities:nil)
    }
    func updateUIViewController(_ view: UIActivityViewController, context: Context) {}
}
enum StudioExport {
    @MainActor static func png<Content:View>(_ art: Content, width:Int, height:Int, name:String) -> ShareDocument? {
        let renderer = ImageRenderer(content:art.frame(width:CGFloat(width),height:CGFloat(height)))
        renderer.scale = 1
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let path = folder.appendingPathComponent(name)
            try png.write(to:path,options:.atomic)
            return ShareDocument(url:path)
        } catch { return nil }
    }
}

