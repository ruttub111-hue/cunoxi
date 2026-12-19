import Foundation

struct PhotoPose: Equatable {
    var zoom = 1.0
    var x = 0.0
    var y = 0.0
    var turns = 0
    var stretch = false
    init(zoom: Double = 1, x: Double = 0, y: Double = 0, turns: Int = 0, stretch: Bool = false) {
        self.zoom = zoom; self.x = x; self.y = y
        self.turns = ((turns % 4) + 4) % 4
        self.stretch = stretch
    }

    var rotated: PhotoPose {
        PhotoPose(zoom: zoom, x: 0, y: 0, turns: (turns + 1) % 4, stretch: stretch)
    }
}

struct PhotoPlacement {
    var width: Double
    var height: Double
    var x: Double
    var y: Double
}

enum StudioMath {
    static func place(imageWidth: Double, imageHeight: Double,
                      width: Double, height: Double, pose: PhotoPose) -> PhotoPlacement {
        let w = max(1, width), h = max(1, height)
        let iw = max(1, imageWidth), ih = max(1, imageHeight)
        let flipped = pose.turns % 2 != 0
        let z = min(5, max(1, pose.zoom))
        let cover = max((flipped ? h : w) / iw, (flipped ? w : h) / ih)
        let rw = (pose.stretch ? (flipped ? h : w) : iw * cover) * z
        let rh = (pose.stretch ? (flipped ? w : h) : ih * cover) * z
        let maxX = max(0, ((flipped ? rh : rw) - w) / 2)
        let maxY = max(0, ((flipped ? rw : rh) - h) / 2)
        return PhotoPlacement(width: rw, height: rh, x: min(maxX,max(-maxX,pose.x*w)),
                              y: min(maxY,max(-maxY,pose.y*h)))
    }

    static func pixels(width: String, height: String) -> (Int, Int)? {
        guard let w = Int(width.trimmingCharacters(in: .whitespacesAndNewlines)),
              let h = Int(height.trimmingCharacters(in: .whitespacesAndNewlines)),
              (256...4096).contains(w), (256...4096).contains(h),
              w * h <= 12_000_000 else { return nil }
        return (w,h)
    }
}

