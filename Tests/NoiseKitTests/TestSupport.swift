import NoiseKit

/// Sample rates every spectral test runs at: the two common device rates and a high one.
let rates: [Double] = [44_100, 48_000, 96_000]

/// The first `count` samples of a fresh copy of `generator`.
func samples<G: MonoGenerator>(of generator: G, count: Int) -> [Float] {
    var g = generator
    return (0..<count).map { _ in g.next() }
}

/// The first 2^20 samples (about 22 s at 48 kHz) of white, pink or brown noise with seed 1, memoised per sound and
/// rate: the spectral tests of the three noises all read these sequences, and generating them is slow in debug builds.
func noiseSamples(_ id: SoundID, rate: Double) -> [Float] {
    let key = "\(id) \(rate)"
    if let stored = noiseCache[key] { return stored }
    let count = 1 << 20
    let made: [Float]
    switch id {
    case .white: made = samples(of: WhiteNoise(sampleRate: rate, seed: 1), count: count)
    case .pink: made = samples(of: PinkNoise(sampleRate: rate, seed: 1), count: count)
    case .brown: made = samples(of: BrownNoise(sampleRate: rate, seed: 1), count: count)
    default: preconditionFailure("noiseSamples covers white, pink and brown")
    }
    noiseCache[key] = made
    return made
}

private var noiseCache: [String: [Float]] = [:]

/// Largest absolute sample value.
func peak(_ x: [Float]) -> Float {
    x.reduce(0) { max($0, abs($1)) }
}

/// `seconds` of a sound as the factory makes it, rendered in blocks of 512 frames as an audio callback would ask.
/// `brown` is passed to the factory only when given, so the default call is the factory's own default.
func render(_ id: SoundID, rate: Double, seconds: Double, seed: UInt64 = 1, brown: BrownTuning? = nil) -> (l: [Float], r: [Float]) {
    var generator = brown.map { GeneratorFactory.make(id, sampleRate: rate, seed: seed, brown: $0) }
        ?? GeneratorFactory.make(id, sampleRate: rate, seed: seed)
    let frames = Int(rate * seconds)
    var l = [Float](repeating: 0, count: frames)
    var r = [Float](repeating: 0, count: frames)
    l.withUnsafeMutableBufferPointer { left in
        r.withUnsafeMutableBufferPointer { right in
            var done = 0
            while done < frames {
                let block = min(512, frames - done)
                generator.render(left: left.baseAddress! + done, right: right.baseAddress! + done, frames: block)
                done += block
            }
        }
    }
    return (l, r)
}

/// `render` with seed 1, memoised per sound and rate. Long renders are slow in debug builds and several tests read
/// the same 60 s, so at least 60 s is rendered once and each request gets its start, which is what `render` gives:
/// the generators work sample by sample, so block boundaries do not change the output.
func cachedRender(_ id: SoundID, rate: Double, seconds: Double) -> (l: [Float], r: [Float]) {
    let key = "\(id) \(rate)"
    let frames = Int(rate * seconds)
    if renderCache[key] == nil || renderCache[key]!.l.count < frames {
        renderCache[key] = render(id, rate: rate, seconds: max(seconds, 60))
    }
    let stored = renderCache[key]!
    return (Array(stored.l.prefix(frames)), Array(stored.r.prefix(frames)))
}

private var renderCache: [String: (l: [Float], r: [Float])] = [:]

/// Pearson correlation coefficient of two equally long signals.
func correlation(_ x: [Float], _ y: [Float]) -> Double {
    precondition(x.count == y.count && x.count > 1)
    let n = Double(x.count)
    let meanX = x.reduce(0) { $0 + Double($1) } / n
    let meanY = y.reduce(0) { $0 + Double($1) } / n
    var sxy = 0.0, sxx = 0.0, syy = 0.0
    for i in x.indices {
        let dx = Double(x[i]) - meanX
        let dy = Double(y[i]) - meanY
        sxy += dx * dy
        sxx += dx * dx
        syy += dy * dy
    }
    return sxy / (sxx * syy).squareRoot()
}

/// How much the envelope of a signal varies: the peak of each 1024-sample window, then
/// (largest − smallest) / largest. A steady sine gives almost 0; two tones beating in one channel give almost 1.
/// 1024 samples hold at least four periods of a 400 Hz tone at any rate up to 96 kHz, and are less than
/// half of a 16 Hz beat period (23 ms at 44.1 kHz, against 62.5 ms).
func envelopeRipple(_ x: [Float]) -> Double {
    let window = 1024
    precondition(x.count >= 2 * window)
    var peaks: [Float] = []
    var start = 0
    while start + window <= x.count {
        peaks.append(peak(Array(x[start..<(start + window)])))
        start += window
    }
    let largest = Double(peaks.max()!)
    return (largest - Double(peaks.min()!)) / largest
}

/// Indices of the speech spectrum bands the shape test compares, 125 Hz to 8 kHz, and of the 500 Hz band
/// both shapes are aligned at.
let comparedBands = SpeechSpectrum.centers.indices.filter { (125...8000).contains(SpeechSpectrum.centers[$0]) }
let speechAlignmentBand = SpeechSpectrum.centers.firstIndex(of: 500)!

/// Largest absolute difference between consecutive samples. A click shows up as a step larger than the signal's own.
func maxStep(_ x: [Float]) -> Float {
    guard x.count > 1 else { return 0 }
    var largest: Float = 0
    for i in 1..<x.count { largest = max(largest, abs(x[i] - x[i - 1])) }
    return largest
}
