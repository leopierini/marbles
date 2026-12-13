import Foundation

/// How brown noise is shaped beyond the textbook 1/f²: an optional low-pass that takes some of the highs away, the
/// corner of the rumble filter, how alike the two ears are, and a level trim. Every value is clamped to its range
/// when the tuning is made.
public struct BrownTuning: Equatable, Sendable {
    /// Corner of the extra low-pass in hertz, 200...20 000; nil for none (plain brown).
    public var lowPassHz: Double?
    /// 1 (6 dB per octave above the corner) or 2 (12 dB per octave).
    public var lowPassPoles: Int
    /// Corner of the second-order high-pass that removes the infrasonic rumble, 20...80 Hz.
    public var highPassHz: Double
    /// 0: the same noise in both ears; 1: independent noise per ear. In between, the correlation between the ears is
    /// 1 − width, and each ear's level stays the same.
    public var width: Double
    /// Level change in dB, -12...+12, applied after the level alignment.
    public var trimDB: Double

    public static let lowPassRange = 200.0...20_000
    public static let poleRange = 1...2
    public static let highPassRange = 20.0...80
    public static let widthRange = 0.0...1
    public static let trimRange = -12.0...12

    /// Brown noise as the app made it before it could be tuned.
    public static let textbook = BrownTuning(lowPassHz: nil, lowPassPoles: 2, highPassHz: 20, width: 1, trimDB: 0)
    /// The tuning the app ships with.
    public static let standard = textbook

    public init(lowPassHz: Double?, lowPassPoles: Int, highPassHz: Double, width: Double, trimDB: Double) {
        self.lowPassHz = lowPassHz.flatMap { $0.isNaN ? nil : Self.clamp($0, Self.lowPassRange) }
        self.lowPassPoles = min(max(lowPassPoles, Self.poleRange.lowerBound), Self.poleRange.upperBound)
        self.highPassHz = highPassHz.isNaN ? 20 : Self.clamp(highPassHz, Self.highPassRange)
        self.width = width.isNaN ? 1 : Self.clamp(width, Self.widthRange)
        self.trimDB = trimDB.isNaN ? 0 : Self.clamp(trimDB, Self.trimRange)
    }

    /// The same tuning with every value in range, for values set after it was made.
    var clamped: BrownTuning {
        BrownTuning(lowPassHz: lowPassHz, lowPassPoles: lowPassPoles, highPassHz: highPassHz, width: width, trimDB: trimDB)
    }

    /// One line, e.g. "lowPass=1200Hz poles=2 highPass=30Hz width=0.60 trim=+3.0dB"; "lowPass=off" without a low-pass.
    public var summary: String {
        let valid = clamped
        let lowPass = valid.lowPassHz.map { "\(Int($0.rounded()))Hz" } ?? "off"
        let trim = (valid.trimDB * 10).rounded() / 10
        return "lowPass=\(lowPass) poles=\(valid.lowPassPoles) highPass=\(Int(valid.highPassHz.rounded()))Hz"
            + String(format: " width=%.2f trim=%+.1fdB", valid.width, trim == 0 ? 0 : trim)
    }

    private static func clamp(_ x: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(x, range.lowerBound), range.upperBound)
    }
}
