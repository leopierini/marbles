import Foundation

/// Offline endurance check. Inspect both channels of every block without retaining the audio.
@main
struct CheckAudio {
    static func main() {
        let rate = 48_000
        let frames = 512
        var left = [Float](repeating: 0, count: frames)
        var right = left
        var failed = false
        for sound in SoundID.allCases {
            let mixer = Mixer(sampleRate: Double(rate), seed: 1)
            mixer.play(sound)
            var peak: Float = 0
            var invalid = 0, silent = 0, fullScale = 0
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<(rate * 3600 / frames) {
                mixer.render(left: &left, right: &right, frames: frames)
                var leftPeak: Float = 0, rightPeak: Float = 0
                for i in 0..<frames {
                    let l = abs(left[i]), r = abs(right[i])
                    if !l.isFinite || !r.isFinite { invalid += 1 }
                    if l >= 1 || r >= 1 { fullScale += 1 }
                    leftPeak = max(leftPeak, l)
                    rightPeak = max(rightPeak, r)
                }
                if leftPeak == 0 || rightPeak == 0 { silent += 1 }
                peak = max(peak, leftPeak, rightPeak)
            }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            print("\(sound.rawValue)  peak \(peak)  invalid frames \(invalid)  silent blocks \(silent)  full-scale frames \(fullScale)  elapsed \(elapsed)s")
            if invalid > 0 || silent > 0 || fullScale > 0 { failed = true }
        }
        if failed { exit(1) }
    }
}
