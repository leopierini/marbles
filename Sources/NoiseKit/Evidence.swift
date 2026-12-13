import Foundation

/// How much a sound has been studied. The direction of the effect is in the sound's sentences, not here.
public enum EvidenceLevel: String, Codable, Sendable {
    case strong, moderate, weak, none

    /// The words shown next to the dots. These four are the only level words the app uses.
    public var label: String {
        switch self {
        case .strong: return "Strong evidence"
        case .moderate: return "Moderate evidence"
        case .weak: return "Weak evidence"
        case .none: return "No evidence"
        }
    }

    /// Filled dots out of four.
    public var filledDots: Int {
        switch self {
        case .strong: return 4
        case .moderate: return 3
        case .weak: return 2
        case .none: return 0
        }
    }
}

/// A published source. `ref` is its number in `docs/evidence.md`.
public struct Source: Codable, Equatable, Sendable {
    public let ref: Int
    /// As the app displays it, e.g. "Nigg and colleagues".
    public let authors, journal: String
    public let year: Int
    public let url: URL
}

/// A number shown large on an evidence card. `caption` is the small text beside or under it.
public struct Figure: Codable, Sendable {
    public let value, caption: String
    public let unit: String?
    public let source: Int
}

public struct EvidenceCard: Codable, Sendable {
    public let figures: [Figure]
    public let finding: String
    public let findingDetail: String?
    public let notKnown: String
    /// A volume rule of thumb; only the speech-shaped card has one.
    public let tip: String?
    /// The refs shown on the card, in display order. The first is the one "Read the paper" opens.
    public let sources: [Int]
}

public struct SoundContent: Codable, Sendable {
    public let id: SoundID
    /// `name` is shown on the main screen, `shortName` is the tray label.
    public let name, shortName, subtitle: String
    /// Binaural only: the subtitle when the output is surely headphones, and when it is uncertain.
    public let subtitleHeadphones, subtitleUnknownOutput: String?
    public let level: EvidenceLevel
    public let card: EvidenceCard
}

/// Every word and number about the sounds' evidence, as stored in `Content/evidence.json`.
public struct EvidenceContent: Codable, Sendable {
    public let sounds: [SoundContent]
    public let sources: [Source]

    /// All decoding paths enforce the invariants used by the nonoptional UI lookups.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sounds = try values.decode([SoundContent].self, forKey: .sounds)
        sources = try values.decode([Source].self, forKey: .sources)
        try validate()
    }

    /// The content of a sound. Content from `load` has every sound.
    public func content(for id: SoundID) -> SoundContent {
        guard let found = sounds.first(where: { $0.id == id }) else {
            preconditionFailure("evidence content has no sound \(id.rawValue); load it with EvidenceContent.load")
        }
        return found
    }

    /// A source by its ref. Content from `load` has every ref its cards use.
    public func source(_ ref: Int) -> Source {
        guard let found = sources.first(where: { $0.ref == ref }) else {
            preconditionFailure("evidence content has no source \(ref); load it with EvidenceContent.load")
        }
        return found
    }

    /// Reads and validates a content file: every sound exactly once, every source ref once, and every card with at
    /// least one source, each of them listed in `sources`, and covering the sources of its figures.
    public static func load(from url: URL) throws -> EvidenceContent {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw EvidenceContentError("cannot read \(url.path): \(error.localizedDescription)")
        }
        let content: EvidenceContent
        do {
            content = try JSONDecoder().decode(EvidenceContent.self, from: data)
        } catch let error as DecodingError {
            throw EvidenceContentError(describing: error)
        }
        return content
    }

    private func validate() throws {
        var seenSounds = Set<SoundID>()
        for sound in sounds where !seenSounds.insert(sound.id).inserted {
            throw EvidenceContentError("sound \(sound.id.rawValue) appears more than once")
        }
        for id in SoundID.allCases where !seenSounds.contains(id) {
            throw EvidenceContentError("sound \(id.rawValue) is missing")
        }
        var refs = Set<Int>()
        for source in sources where !refs.insert(source.ref).inserted {
            throw EvidenceContentError("source \(source.ref) appears more than once")
        }
        for source in sources {
            let url = source.url
            guard url.scheme == "https", url.host == "doi.org", url.port == nil,
                  url.user == nil, url.password == nil, url.path.hasPrefix("/10."),
                  url.pathComponents.count >= 3 else {
                throw EvidenceContentError("source \(source.ref) needs an HTTPS DOI link")
            }
            try requireText([source.authors, source.journal], in: "source \(source.ref)")
        }
        for sound in sounds {
            let card = sound.card
            let context = "sound \(sound.id.rawValue)"
            try requireText([sound.name, sound.shortName, sound.subtitle, card.finding, card.notKnown,
                             sound.subtitleHeadphones, sound.subtitleUnknownOutput, card.findingDetail, card.tip],
                            in: context)
            guard (1...2).contains(card.figures.count) else {
                throw EvidenceContentError("\(context): the card needs one or two figures")
            }
            for figure in card.figures {
                try requireText([figure.value, figure.caption, figure.unit], in: context)
            }
            guard Set(card.sources).count == card.sources.count else {
                throw EvidenceContentError("\(context): the card lists a source more than once")
            }
            if card.sources.isEmpty {
                throw EvidenceContentError("sound \(sound.id.rawValue): the card lists no sources")
            }
            for ref in card.sources where !refs.contains(ref) {
                throw EvidenceContentError("sound \(sound.id.rawValue): the card cites source \(ref), which is not in sources")
            }
            for figure in card.figures where !card.sources.contains(figure.source) {
                throw EvidenceContentError(
                    "sound \(sound.id.rawValue): figure \(figure.value) cites source \(figure.source), which the card does not list")
            }
        }
    }

    private func requireText(_ fields: [String?], in context: String) throws {
        for case let text? in fields where text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw EvidenceContentError("\(context): display text cannot be blank")
        }
    }
}

/// Why a content file was rejected, in words a contributor editing the file can act on.
public struct EvidenceContentError: Error, CustomStringConvertible, LocalizedError {
    public let description: String
    public var errorDescription: String? { description }

    init(_ message: String) {
        description = "evidence content: " + message
    }

    init(describing error: DecodingError) {
        /// Where in the file, e.g. "sounds[2].card".
        func path(_ context: DecodingError.Context) -> String {
            var path = ""
            for key in context.codingPath {
                if let index = key.intValue {
                    path += "[\(index)]"
                } else {
                    path += (path.isEmpty ? "" : ".") + key.stringValue
                }
            }
            return path.isEmpty ? "top level" : path
        }
        switch error {
        case .keyNotFound(let key, let context):
            self.init("\(path(context)): missing \(key.stringValue)")
        case .valueNotFound(_, let context):
            self.init("\(path(context)): missing value")
        case .typeMismatch(let type, let context):
            self.init("\(path(context)): expected \(type)")
        case .dataCorrupted(let context):
            // For invalid JSON the parser's own debug text says where; the localized one only says "wrong format".
            let parser = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
            self.init("\(path(context)): \(parser ?? context.debugDescription)")
        @unknown default:
            self.init("\(error)")
        }
    }
}
