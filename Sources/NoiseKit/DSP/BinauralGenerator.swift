import Foundation

/// Binaural beats: a steady 400 Hz tone in the left ear and a steady 416 Hz tone in the right, so the 16 Hz beat
/// exists only between the ears. Each channel is a pure sine of constant amplitude: nothing is modulated.
public struct BinauralGenerator: StereoGenerator {
    public static let leftHz = 400.0
    public static let rightHz = 416.0

    private let amplitude: Double
    /// Phase advance per sample, in cycles.
    private let leftStep: Double
    private let rightStep: Double
    /// Phase in cycles, kept in 0..<1 so it never loses precision.
    private var leftPhase = 0.0
    private var rightPhase = 0.0

    /// `amplitude` is the peak value of each tone.
    public init(sampleRate: Double, amplitude: Double) {
        self.amplitude = amplitude
        leftStep = Self.leftHz / sampleRate
        rightStep = Self.rightHz / sampleRate
    }

    public mutating func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        for i in 0..<frames {
            left[i] = Float(amplitude * sin(2 * Double.pi * leftPhase))
            right[i] = Float(amplitude * sin(2 * Double.pi * rightPhase))
            leftPhase += leftStep
            if leftPhase >= 1 { leftPhase -= 1 }
            rightPhase += rightStep
            if rightPhase >= 1 { rightPhase -= 1 }
        }
    }
}
