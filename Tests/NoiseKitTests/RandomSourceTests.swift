import XCTest
import NoiseKit

final class RandomSourceTests: XCTestCase {
    private let draws = 1_000_000

    func testUniformStaysInRangeWithZeroMean() {
        var random = RandomSource(seed: 1)
        var sum = 0.0
        for _ in 0..<draws {
            let u = random.uniform()
            XCTAssert((-1...1).contains(u), "\(u) out of -1...1")
            sum += Double(u)
        }
        XCTAssertEqual(sum / Double(draws), 0, accuracy: 0.01)
    }

    func testGaussianHasZeroMeanUnitVariance() {
        var random = RandomSource(seed: 1)
        var sum = 0.0, sumOfSquares = 0.0
        for _ in 0..<draws {
            let g = Double(random.gaussian())
            sum += g
            sumOfSquares += g * g
        }
        let mean = sum / Double(draws)
        XCTAssertEqual(mean, 0, accuracy: 0.01)
        XCTAssertEqual(sumOfSquares / Double(draws) - mean * mean, 1, accuracy: 0.01)
    }
}
