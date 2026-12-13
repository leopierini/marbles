import Foundation
import NoiseKit

/// The evidence content that `Scripts/build-app.sh` copies into the app bundle.
public enum BundledContent {
    public static func load() throws -> EvidenceContent {
        // The signed app is self-contained. Only SwiftPM command-line builds use its resource bundle.
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        guard let url = bundle.url(forResource: "evidence", withExtension: "json") else {
            throw MissingContent()
        }
        return try EvidenceContent.load(from: url)
    }

    /// The content, or a message on standard error and exit code 1: the screen cannot be shown without it.
    public static func loadOrExit() -> EvidenceContent {
        do {
            return try load()
        } catch {
            FileHandle.standardError.write(Data("cannot load the evidence content: \(error)\n".utf8))
            exit(1)
        }
    }
}

struct MissingContent: Error, CustomStringConvertible {
    let description = "evidence.json is missing from the app bundle"
}
