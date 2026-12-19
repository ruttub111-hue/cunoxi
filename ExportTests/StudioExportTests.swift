import XCTest
import SwiftUI
import CoreGraphics
import ImageIO
@testable import TendiesStudio

final class StudioExportTests: XCTestCase {
    @MainActor
    func testWallpaperSavesRealPNGAtChosenSize() throws {
        let doc = try XCTUnwrap(StudioExport.png(WallpaperArt(draft:WallpaperDraft()),
                                                width:300,height:640,name:"wallpaper-test.png"))
        defer { try? FileManager.default.removeItem(at:doc.url.deletingLastPathComponent()) }
        let png = try checkPNG(doc.url,width:300,height:640)
        XCTAssertGreaterThan(try colorCount(png),1,"Export must contain the gradient, not a blank frame")
    }

    @MainActor
    func testPasscodeDesignExportsNumberedGrid() throws {
        var draft=ThemeDraft()
        draft.fontBold=true
        draft.language = .en
        let doc = try XCTUnwrap(StudioExport.png(KeyArt(draft:draft,watermark:true),
                                                width:500,height:630,name:"design-test.png"))
        defer { try? FileManager.default.removeItem(at:doc.url.deletingLastPathComponent()) }
        let png = try checkPNG(doc.url,width:500,height:630)
        XCTAssertGreaterThan(try colorCount(png),1,"Export must include the composed grid")
    }

    private func checkPNG(_ url:URL,width:Int,height:Int) throws -> CGImage {
        let data=try Data(contentsOf:url)
        XCTAssertEqual(Array(data.prefix(8)),[UInt8](arrayLiteral:137,80,78,71,13,10,26,10))
        let source=try XCTUnwrap(CGImageSourceCreateWithData(data as CFData,nil))
        let image=try XCTUnwrap(CGImageSourceCreateImageAtIndex(source,0,nil))
        XCTAssertEqual(image.width,width)
        XCTAssertEqual(image.height,height)
        return image
    }

    private func colorCount(_ image:CGImage) throws -> Int {
        let bitmap=try XCTUnwrap(CGContext(data:nil,width:12,height:12,bitsPerComponent:8,bytesPerRow:48,
                                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.draw(image,in:CGRect(x:0,y:0,width:12,height:12))
        let data=try XCTUnwrap(bitmap.data?.assumingMemoryBound(to:UInt8.self))
        var found=Set<Int>()
        for i in 0..<144 {
            let k=i*4
            found.insert((Int(data[k])<<16) | (Int(data[k+1])<<8) | Int(data[k+2]))
        }
        return found.count
    }
}

