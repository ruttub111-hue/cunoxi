import SwiftUI

struct ParticlesLayerView: View {
    let data: ParticlesLayerData
    let canvasSize: CGSize
    var isPlaying = true
    var fixedTime: Double? = nil
    var body: some View {
        Group {
            if let fixedTime {
                Image(uiImage: ParticleSimulation.image(data: data, size: canvasSize, time: fixedTime)).resizable()
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
                    Image(uiImage: ParticleSimulation.image(data: data, size: canvasSize,
                        time: isPlaying ? timeline.date.timeIntervalSinceReferenceDate : 0)).resizable()
                }
            }
        }.frame(width: canvasSize.width, height: canvasSize.height).allowsHitTesting(false)
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}
