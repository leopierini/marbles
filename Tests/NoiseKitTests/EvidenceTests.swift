import Foundation
import XCTest
@testable import NoiseKit

final class EvidenceTests: XCTestCase {
    /// The shipped content file, found from this source file: Tests/NoiseKitTests/ → repository root.
    let contentURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Content/evidence.json")

    /// Loaded fresh for each test, so a broken file fails every test with the loader's message instead of crashing.
    var c: EvidenceContent!

    override func setUpWithError() throws {
        c = try EvidenceContent.load(from: contentURL)
    }

    func testShippedFileLoads() {
        XCTAssertNoThrow(try EvidenceContent.load(from: contentURL))
    }

    func testEverySoundPresentOnce() {
        XCTAssertEqual(Set(c.sounds.map(\.id)), Set(SoundID.allCases))
        XCTAssertEqual(c.sounds.count, 5)
    }

    func testLevelsMatchSpec() {
        let levels = Dictionary(uniqueKeysWithValues: c.sounds.map { ($0.id, $0.level) })
        XCTAssertEqual(levels, [.speechShaped: .moderate, .white: .moderate, .pink: .weak, .binaural: .weak, .brown: .none])
    }

    func testLevelLabelsAndDots() {
        XCTAssertEqual(EvidenceLevel.strong.label, "Strong evidence")
        XCTAssertEqual(EvidenceLevel.moderate.label, "Moderate evidence")
        XCTAssertEqual(EvidenceLevel.weak.label, "Weak evidence")
        XCTAssertEqual(EvidenceLevel.none.label, "No evidence")
        XCTAssertEqual(EvidenceLevel.strong.filledDots, 4)
        XCTAssertEqual(EvidenceLevel.moderate.filledDots, 3)
        XCTAssertEqual(EvidenceLevel.weak.filledDots, 2)
        XCTAssertEqual(EvidenceLevel.none.filledDots, 0)
    }

    func testEveryFigureAndCardHasAKnownSource() {
        for s in c.sounds {
            XCTAssertFalse(s.card.sources.isEmpty, "\(s.id)")
            for f in s.card.figures { XCTAssertTrue(s.card.sources.contains(f.source), "\(s.id) figure \(f.value)") }
            for r in s.card.sources { XCTAssertNotNil(c.sources.first { $0.ref == r }, "\(s.id) source \(r)") }
        }
    }

    /// The figures each card shows, as verified against the papers listed in docs/evidence.md. Changing a number in
    /// the content file means checking it against its source and updating this list.
    func testFiguresMatchVerifiedValues() {
        let verified: [SoundID: [String]] = [
            .speechShaped: ["14"],
            .white: ["+0.25", "\u{2212}0.21"],
            .pink: ["1"],
            .binaural: ["+0.40", "1,000"],
            .brown: ["0"],
        ]
        for id in SoundID.allCases {
            XCTAssertEqual(c.content(for: id).card.figures.map(\.value), verified[id], "\(id)")
        }
    }

    func testBinauralCardShowsTwoSources() {
        XCTAssertEqual(c.content(for: .binaural).card.sources, [62, 6])
    }

    func testOnlySpeechShapedHasVolumeTip() {
        XCTAssertEqual(c.content(for: .speechShaped).card.tip, "Raise it until voices blur, then stop")
        for id in SoundID.allCases where id != .speechShaped { XCTAssertNil(c.content(for: id).card.tip, "\(id)") }
    }

    func testSourceURLsAreDOIs() {
        for s in c.sources { XCTAssertEqual(s.url.host, "doi.org", "source \(s.ref)") }
    }

    func testNoForbiddenClaims() throws {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: contentURL))
        let allText = strings(in: json).joined(separator: "\n").lowercased()
        XCTAssertFalse(allText.isEmpty)
        for bad in ["proven", "boost", "improves focus", "cure", "treat", "%", "brain waves", "entrain"] {
            XCTAssertFalse(allText.contains(bad), "forbidden: \(bad)")
        }
    }

    func testLoadRejectsMissingSource() throws {
        var json = try String(contentsOf: contentURL, encoding: .utf8)
        let ref6 = """
            {
              "ref": 6,
              "authors": "Klichowski and colleagues",
              "journal": "Scientific Reports",
              "year": 2023,
              "url": "https://doi.org/10.1038/s41598-023-38313-4"
            },
        """
        XCTAssertTrue(json.contains(ref6))
        json = json.replacingOccurrences(of: ref6, with: "")
        XCTAssertThrowsError(try EvidenceContent.load(from: tempFile(json))) { error in
            let message = String(describing: error)
            XCTAssertTrue(message.contains("binaural"), message)
            XCTAssertTrue(message.contains("source 6"), message)
        }
    }

    func testLoadRejectsRepeatedSound() throws {
        var json = try String(contentsOf: contentURL, encoding: .utf8)
        json = json.replacingOccurrences(of: "\"id\": \"brown\"", with: "\"id\": \"white\"")
        XCTAssertThrowsError(try EvidenceContent.load(from: tempFile(json))) { error in
            XCTAssertTrue(String(describing: error).contains("white"), String(describing: error))
        }
    }

    func testRejectsUnsafePaperLinksEvenWhenDecodedDirectly() throws {
        let json = try String(contentsOf: contentURL, encoding: .utf8)
        for link in ["file:///tmp", "http://doi.org", "https://doi.org.example.com", "https://user@doi.org"] {
            let data = Data(json.replacingOccurrences(of: "https://doi.org", with: link).utf8)
            XCTAssertThrowsError(try JSONDecoder().decode(EvidenceContent.self, from: data)) { error in
                XCTAssertTrue(String(describing: error).contains("DOI"), "\(error)")
            }
        }
    }

    func testRejectsBrokenCardLayouts() throws {
        let json = try String(contentsOf: contentURL, encoding: .utf8)
        for (old, new) in [("[62, 6]", "[62, 6, 6]"), ("lab studies, 34 tests", "   ")] {
            let invalid = json.replacingOccurrences(of: old, with: new)
            XCTAssertThrowsError(try EvidenceContent.load(from: tempFile(invalid)))
        }
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var sounds = try XCTUnwrap(object["sounds"] as? [[String: Any]])
        var card = try XCTUnwrap(sounds[0]["card"] as? [String: Any])
        card["figures"] = []
        sounds[0]["card"] = card
        object["sounds"] = sounds
        let data = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try JSONDecoder().decode(EvidenceContent.self, from: data))
    }

    func testLoadRejectsMalformedJSON() {
        XCTAssertThrowsError(try EvidenceContent.load(from: tempFile("{")))
    }

    // MARK: - Helpers

    /// Every string value in a JSONSerialization tree.
    private func strings(in value: Any) -> [String] {
        switch value {
        case let s as String: return [s]
        case let a as [Any]: return a.flatMap { strings(in: $0) }
        case let d as [String: Any]: return d.values.flatMap { strings(in: $0) }
        default: return []
        }
    }

    /// Writes `text` to a fresh temporary file, removed when the test ends.
    private func tempFile(_ text: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("evidence-\(UUID().uuidString).json")
        try! text.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
}
