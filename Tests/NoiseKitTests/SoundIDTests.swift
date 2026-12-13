import XCTest
@testable import NoiseKit

final class SoundIDTests: XCTestCase {
    func testTrayOrder() {
        XCTAssertEqual(SoundID.allCases, [.speechShaped, .white, .pink, .binaural, .brown])
    }
}
