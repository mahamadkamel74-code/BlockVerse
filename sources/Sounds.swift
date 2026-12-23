import AVFoundation

// Original sounds, generated in code.
enum Sounds {
    // Soft, muffled footstep: filtered noise with a quick fade.
    static let step: AVAudioPlayer? = {
        var low: Float = 0
        return make(0.09) { _, p in
            low += (Float.random(in: -1...1) - low) * 0.12
            return low * min(1, p * 20) * pow(1 - p, 3) * 1.1
        }
    }()
    // Short airy whoosh.
    static let jump: AVAudioPlayer? = {
        var low: Float = 0
        return make(0.22) { _, p in
            low += (Float.random(in: -1...1) - low) * (0.04 + 0.2 * p)
            return low * sin(.pi * p) * 0.7
        }
    }()
    static let land = make(0.15) { t, p in
        (sin(2 * .pi * 90 * t) + Float.random(in: -0.3...0.3)) * (1 - p) * 0.5
    }
    static let fall = make(0.7) { t, p in sin(2 * .pi * (600 - 350 * t) * t) * (1 - p) * 0.4 }

    static func play(_ player: AVAudioPlayer?) {
        if UserDefaults.standard.bool(forKey: "mute") { return }
        player?.currentTime = 0
        player?.play()
    }

    private static func make(_ seconds: Float, _ wave: (Float, Float) -> Float) -> AVAudioPlayer? {
        let rate: UInt32 = 22050
        let count = Int(seconds * Float(rate))
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func num<T: FixedWidthInteger>(_ v: T) {
            withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
        }
        text("RIFF"); num(UInt32(36 + count * 2)); text("WAVEfmt ")
        num(UInt32(16)); num(UInt16(1)); num(UInt16(1))
        num(rate); num(rate * 2); num(UInt16(2)); num(UInt16(16))
        text("data"); num(UInt32(count * 2))
        for i in 0..<count {
            let v = wave(Float(i) / Float(rate), Float(i) / Float(count))
            num(Int16(max(-1, min(1, v)) * 32000))
        }
        let player = try? AVAudioPlayer(data: data)
        player?.prepareToPlay()
        return player
    }
}
