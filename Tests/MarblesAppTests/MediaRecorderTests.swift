import AppKit
import AVFoundation
import MarblesContent
import NoiseKit
import SwiftUI
import XCTest
@testable import MarblesApp

/// Records the README's clips from the app's real views. `Scripts/make-media.sh` sets `MARBLES_MEDIA_DIR` and runs
/// this; without it the test is skipped.
///
/// Each clip hosts `RootView` in a window placed outside every screen, drives it with local mouse events along a
/// drawn pointer, and writes what the window shows to a movie. The player runs on an audio stand-in that makes no
/// sound and notes each command with its time, so the clip's sound can be rendered afterwards by the same mixer
/// the app plays through. No system input, audio device or user preference is touched.
@MainActor
final class MediaRecorderTests: XCTestCase {
    func testRecordMedia() throws {
        guard let path = ProcessInfo.processInfo.environment["MARBLES_MEDIA_DIR"] else {
            throw XCTSkip("Set MARBLES_MEDIA_DIR to record the README clips")
        }
        let dir = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        _ = NSApplication.shared
        let only = ProcessInfo.processInfo.environment["MARBLES_MEDIA_ONLY"]
        if only == nil || only == "stills" {
            try Stills.writeAll(to: dir)
        }
        for clip in Clip.all where only == nil || only == clip.name {
            for scheme in clip.schemes {
                let name = "\(clip.name)-\(scheme == .dark ? "dark" : "light")"
                let stage = try Stage(scheme: scheme, route: clip.route)
                try stage.record(to: dir.appendingPathComponent("\(name).mov")) { clip.script(stage) }
                if clip.sound {
                    try stage.audio.render(to: dir.appendingPathComponent("\(name).wav"), duration: stage.duration)
                }
                print("recorded \(name): \(String(format: "%.1f", stage.duration)) s, \(stage.frames) frames")
            }
        }
    }
}

// MARK: - Clips

@MainActor private struct Clip {
    let name: String
    var schemes: [ColorScheme] = [.light, .dark]
    var route = RouteState(deviceUID: "media-speakers", kind: .speakers, systemVolume: 0.4)
    /// Whether the clip's sound is rendered beside its movie.
    var sound = false
    let script: (Stage) -> Void

    static let headphones = RouteState(deviceUID: "media-headphones", kind: .headphones, systemVolume: 0.4)

    static let all = [
        // The tour: every way to play and stop, a card, the volume.
        // The tour: all five sounds, by tap and by drag, the card with the bluntest finding, the volume.
        Clip(name: "demo", route: headphones, sound: true) { stage in
            stage.park(CGPoint(x: 236, y: 296))
            stage.wait(1.0)
            stage.click(stage.slot(.speechShaped))
            stage.wait(2.3)
            stage.click(stage.slot(.pink))
            stage.wait(2.1)
            stage.click(stage.slot(.white))
            stage.wait(2.3)
            stage.click(stage.slot(.binaural))
            stage.wait(2.3)
            stage.drag(from: stage.slot(.brown), to: stage.well)
            stage.wait(1.9)
            stage.click(stage.evidence)
            stage.wait(3.8)
            stage.click(stage.done)
            stage.wait(0.9)
            stage.drag(from: stage.volume(stage.player.volume), to: stage.volume(0.6), seconds: 0.9)
            stage.wait(1.1)
            stage.click(stage.well)
            stage.wait(1.8)
        },
        Clip(name: "clip-marbles") { stage in
            stage.park(CGPoint(x: 226, y: 292))
            stage.wait(0.8)
            stage.click(stage.slot(.white))
            stage.wait(1.8)
            stage.drag(from: stage.slot(.brown), to: stage.well)
            stage.wait(1.8)
            stage.drag(from: stage.well, to: stage.slot(.brown))
            stage.wait(1.6)
        },
        Clip(name: "clip-headphones") { stage in
            stage.player.tap(.pink)
            stage.park(CGPoint(x: 150, y: 300))
            stage.wait(1.0)
            stage.click(stage.slot(.binaural))
            stage.wait(3.6)
            stage.player.routeChanged(headphones)
            stage.wait(0.6)
            stage.click(stage.slot(.binaural))
            stage.wait(2.4)
        },
    ]
}

// MARK: - Stills

/// The README's still images, drawn by the app's own views: each sound's marble, the app icon, and a row of
/// evidence cards with the panel's corners and shadow on a clear background.
@MainActor private enum Stills {
    static func writeAll(to dir: URL) throws {
        let content = try BundledContent.load()
        for sound in SoundID.allCases {
            try write(MarbleView(sound: sound, diameter: 96).padding(16),
                      to: dir.appendingPathComponent("marble-\(content.content(for: sound).shortName).png"), scale: 2)
        }
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .dark ? "dark" : "light"
            try write(AppIcon(scheme: scheme), to: dir.appendingPathComponent("icon-\(suffix).png"), scale: 1)
            try write(AppIconArtwork(scheme: scheme).frame(width: 1024, height: 1024),
                      to: dir.appendingPathComponent("icon-artwork-\(suffix).png"), scale: 1)
            try write(cards([.speechShaped, .white, .brown], content: content, scheme: scheme),
                      to: dir.appendingPathComponent("cards-\(suffix).png"), scale: 2)
        }
    }

    private static func cards(_ sounds: [SoundID], content: EvidenceContent, scheme: ColorScheme) -> some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(sounds, id: \.self) { id in
                let sound = content.content(for: id)
                EvidenceCardView(sound: sound, sources: sound.card.sources.map(content.source),
                                 onOpen: { _ in }, onDone: {})
                    .clipShape(RoundedRectangle(cornerRadius: Theme.panelCornerRadius, style: .continuous))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.55 : 0.22), radius: 22, x: 0, y: 10)
            }
        }
        .padding(.horizontal, 40)
        .padding(.top, 24)
        .padding(.bottom, 52)
        .environment(\.colorScheme, scheme)
    }

    private static func write(_ view: some View, to url: URL, scale: CGFloat) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = false
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw MediaError("could not render \(url.lastPathComponent)") }
        try png.write(to: url)
    }
}

/// The app icon on Apple's 1024-point grid: a tile of the panel's colour holding the well and the default sound's
/// marble, as they are drawn in the panel. This is the README's picture and the icon of macOS 15.
private struct AppIcon: View {
    let scheme: ColorScheme

    var body: some View {
        AppIconArtwork(scheme: scheme)
            .frame(width: 824, height: 824)
            .background(Theme.palette(scheme).panel)
            .clipShape(RoundedRectangle(cornerRadius: 185.4, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 10)
            .frame(width: 1024, height: 1024)
    }
}

/// The well and the marble alone, filling whatever frame they are given. macOS 26 and later draw the tile
/// themselves, in the light or the dark appearance, and take only this from `Resources/AppIcon.icon`.
private struct AppIconArtwork: View {
    let scheme: ColorScheme

    /// The tile's side at the panel's own scale.
    private static let tile: CGFloat = 220

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                WellView()
                MarbleView(sound: Player.defaultSound, diameter: Theme.wellMarbleDiameter)
            }
            .frame(width: Self.tile, height: Self.tile)
            .environment(\.colorScheme, scheme)
            .scaleEffect(geometry.size.width / Self.tile)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

// MARK: - Stage

/// One clip's window: the panel on a plain backdrop with a drawn pointer, and the means to act on it and film it.
@MainActor private final class Stage {
    /// The filmed area, in points. The panel hangs from `panelTop`, centred, as it hangs under the menu bar.
    static let size = CGSize(width: 368, height: 540)
    static let panelTop: CGFloat = 36
    static let framesPerSecond = 30.0
    /// GitHub's page colour in each theme, so a clip sits on the README as the panel sits on the desktop.
    static func backdrop(_ scheme: ColorScheme) -> NSColor {
        scheme == .dark ? NSColor(srgbRed: 13 / 255, green: 17 / 255, blue: 23 / 255, alpha: 1) : .white
    }

    let player: Player
    let audio = RecordingAudio()
    private(set) var duration: TimeInterval = 0
    private(set) var frames = 0

    private let window: NSWindow
    private let root: NSView
    private let pointer = CALayer()
    private var position = CGPoint.zero
    private var pressed = false

    init(scheme: ColorScheme, route: RouteState) throws {
        let content = try BundledContent.load()
        player = Player(audio: audio, clock: SystemClock(), settings: MemorySettings(), route: route)

        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        let hosting = NSHostingView(rootView: RootView(player: player, content: content))
        hosting.translatesAutoresizingMaskIntoConstraints = false

        // The panel's rounded corners and shadow, as `PanelController` and the window server give them.
        let corners = NSView()
        corners.wantsLayer = true
        corners.layer?.cornerRadius = Theme.panelCornerRadius
        corners.layer?.cornerCurve = .continuous
        corners.layer?.masksToBounds = true
        corners.translatesAutoresizingMaskIntoConstraints = false
        corners.addSubview(hosting)

        let shadow = NSView()
        shadow.wantsLayer = true
        shadow.layer?.cornerRadius = Theme.panelCornerRadius
        shadow.layer?.cornerCurve = .continuous
        shadow.layer?.backgroundColor = NSColor(Theme.palette(scheme).panel).cgColor
        shadow.layer?.shadowColor = NSColor.black.cgColor
        shadow.layer?.shadowOpacity = scheme == .dark ? 0.55 : 0.22
        shadow.layer?.shadowRadius = 22
        shadow.layer?.shadowOffset = CGSize(width: 0, height: -10)
        shadow.translatesAutoresizingMaskIntoConstraints = false

        let backdrop = NSView(frame: NSRect(origin: .zero, size: Self.size))
        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = Self.backdrop(scheme).cgColor
        backdrop.addSubview(shadow)
        backdrop.addSubview(corners)
        NSLayoutConstraint.activate([
            hosting.topAnchor.constraint(equalTo: corners.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: corners.bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: corners.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: corners.trailingAnchor),
            corners.topAnchor.constraint(equalTo: backdrop.topAnchor, constant: Self.panelTop),
            corners.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            shadow.topAnchor.constraint(equalTo: corners.topAnchor),
            shadow.bottomAnchor.constraint(equalTo: corners.bottomAnchor),
            shadow.leadingAnchor.constraint(equalTo: corners.leadingAnchor),
            shadow.trailingAnchor.constraint(equalTo: corners.trailingAnchor),
        ])
        root = hosting

        window = NSWindow(contentRect: NSRect(origin: Self.offScreen, size: Self.size),
                          styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.contentView = backdrop
        window.setFrameOrigin(Self.offScreen)
        window.orderFrontRegardless()
        backdrop.layoutSubtreeIfNeeded()

        if let image = NSCursor.arrow.image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            pointer.contents = image
            pointer.bounds = CGRect(origin: .zero, size: NSCursor.arrow.image.size)
            // The layer is placed by the arrow's tip.
            let hotSpot = NSCursor.arrow.hotSpot
            pointer.anchorPoint = CGPoint(x: hotSpot.x / pointer.bounds.width,
                                          y: 1 - hotSpot.y / pointer.bounds.height)
            pointer.zPosition = 100
            pointer.actions = ["position": NSNull()]
            backdrop.layer?.addSublayer(pointer)
        }
        wait(0.3)
    }

    /// Far from every screen: the window server still draws the window, and nothing shows.
    private static let offScreen = CGPoint(x: -20_000, y: -20_000)

    // MARK: Places, in the panel's coordinates, from its top left

    private var height: CGFloat { root.fittingSize.height }
    var well: CGPoint {
        CGPoint(x: Theme.panelWidth / 2, y: Theme.panelPadding + Theme.wellTop + Theme.wellDiameter / 2)
    }
    private var trayY: CGFloat {
        height - Theme.panelPadding - Theme.volumeRowHeight - Theme.volumeTop - Theme.trayLabelsHeight
            - Theme.trayLabelsTop - Theme.trayHeight / 2
    }
    func slot(_ sound: SoundID) -> CGPoint {
        let index = CGFloat(SoundID.allCases.firstIndex(of: sound) ?? 0)
        let inset = Theme.panelPadding + Theme.trayHorizontalPadding
        let column = (Theme.panelWidth - 2 * inset) / CGFloat(SoundID.allCases.count)
        return CGPoint(x: inset + column * (index + 0.5), y: trayY)
    }
    /// The evidence row of the playing sound.
    var evidence: CGPoint {
        CGPoint(x: Theme.panelWidth / 2 + 14, y: trayY - Theme.trayHeight / 2 - Theme.trayTop - Theme.evidence.lineHeight / 2)
    }
    /// The card's "Done" pill.
    var done: CGPoint { CGPoint(x: Theme.panelWidth - Theme.panelPadding - 38, y: height - Theme.panelPadding - 18) }
    /// The volume handle's place at `value`.
    func volume(_ value: Double) -> CGPoint {
        let left = Theme.panelPadding + 16 + Theme.volumeIconSpacing
        let right = Theme.panelWidth - Theme.panelPadding - 20 - Theme.volumeIconSpacing
        let handle = Theme.volumeHandleDiameter
        return CGPoint(x: left + handle / 2 + (right - left - handle) * value,
                       y: height - Theme.panelPadding - Theme.volumeRowHeight / 2)
    }

    // MARK: Acting

    func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// Puts the pointer somewhere without travelling there.
    func park(_ point: CGPoint) {
        position = point
        placePointer()
    }

    func click(_ point: CGPoint) {
        glide(to: point, seconds: travelTime(to: point))
        wait(0.18)
        send(.leftMouseDown)
        wait(0.09)
        send(.leftMouseUp)
    }

    func drag(from: CGPoint, to: CGPoint, seconds: TimeInterval = 0.75) {
        glide(to: from, seconds: travelTime(to: from))
        wait(0.2)
        send(.leftMouseDown)
        wait(0.12)
        glide(to: to, seconds: seconds)
        wait(0.16)
        send(.leftMouseUp)
    }

    private func travelTime(to point: CGPoint) -> TimeInterval {
        let distance = hypot(point.x - position.x, point.y - position.y)
        return min(max(0.35 + Double(distance) / 600, 0.4), 0.85)
    }

    /// Moves the pointer along a slightly bowed path, easing in and out, dragging if the button is down.
    private func glide(to end: CGPoint, seconds: TimeInterval) {
        let start = position
        let began = CACurrentMediaTime()
        let bow = hypot(end.x - start.x, end.y - start.y) * 0.08
        let normal = CGPoint(x: -(end.y - start.y), y: end.x - start.x)
        let length = max(hypot(normal.x, normal.y), 1)
        while true {
            let t = min((CACurrentMediaTime() - began) / seconds, 1)
            let eased = t * t * (3 - 2 * t)
            let lift = sin(.pi * eased) * bow
            position = CGPoint(x: start.x + (end.x - start.x) * eased + normal.x / length * lift,
                               y: start.y + (end.y - start.y) * eased + normal.y / length * lift)
            placePointer()
            if pressed { send(.leftMouseDragged) }
            if t >= 1 { break }
            wait(1 / 120)
        }
    }

    private func placePointer() {
        pointer.position = CGPoint(x: (Self.size.width - Theme.panelWidth) / 2 + position.x,
                                   y: Self.size.height - Self.panelTop - position.y)
    }

    private func send(_ type: NSEvent.EventType) {
        if type == .leftMouseDown { pressed = true }
        if type == .leftMouseUp { pressed = false }
        guard let event = NSEvent.mouseEvent(
            with: type, location: pointer.position, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
        else { return }
        window.sendEvent(event)
    }

    // MARK: Filming

    /// The movie being written.
    private struct Film {
        let writer: AVAssetWriter
        let input: AVAssetWriterInput
        let adaptor: AVAssetWriterInputPixelBufferAdaptor
        let began: CFTimeInterval
        var failure: Error?
    }
    private var film: Film?
    private static let pixels = (width: Int(size.width) * 2, height: Int(size.height) * 2)

    /// Films the window while `script` runs.
    func record(to url: URL, script: () -> Void) throws {
        try? FileManager.default.removeItem(at: url)
        let (width, height) = Self.pixels
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes4444, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? MediaError("could not start \(url.lastPathComponent)") }
        writer.startSession(atSourceTime: .zero)

        let began = CACurrentMediaTime()
        audio.began = began
        film = Film(writer: writer, input: input, adaptor: adaptor, began: began)
        let timer = Timer(timeInterval: 1 / Self.framesPerSecond, repeats: true) { [self] _ in
            MainActor.assumeIsolated { takeFrame() }
        }
        RunLoop.main.add(timer, forMode: .common)
        script()
        timer.invalidate()
        duration = CACurrentMediaTime() - began
        window.orderOut(nil)
        let failure = film?.failure
        film = nil

        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: duration, preferredTimescale: 600))
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        finished.wait()
        if let failure { throw failure }
        if writer.status != .completed { throw writer.error ?? MediaError("could not finish \(url.lastPathComponent)") }
    }

    /// Adds what the window shows now to the movie, at the time it was taken.
    private func takeFrame() {
        guard let film, film.failure == nil, film.input.isReadyForMoreMediaData,
              let pool = film.adaptor.pixelBufferPool else { return }
        let (width, height) = Self.pixels
        do {
            let image = try capture()
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let buffer = made, let space = CGColorSpace(name: CGColorSpace.sRGB) else {
                throw MediaError("no pixel buffer")
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let time = CMTime(seconds: CACurrentMediaTime() - film.began, preferredTimescale: 600)
            if film.adaptor.append(buffer, withPresentationTime: time) { frames += 1 }
        } catch {
            self.film?.failure = error
        }
    }

    /// The window as the window server draws it. `CGWindowListCreateImage` gives an app its own windows without the
    /// screen recording permission; the SDK hides it from Swift, so it is looked up by name.
    private func capture() throws -> CGImage {
        typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            throw MediaError("CGWindowListCreateImage is not available")
        }
        let createImage = unsafeBitCast(symbol, to: CreateImage.self)
        let includingWindow: UInt32 = 1 << 3, ignoreFraming: UInt32 = 1 << 0, bestResolution: UInt32 = 1 << 3
        guard let image = createImage(.null, includingWindow, UInt32(window.windowNumber),
                                      ignoreFraming | bestResolution)?.takeRetainedValue()
        else { throw MediaError("the window could not be captured") }
        return image
    }
}

// MARK: - Sound

/// Notes what the player asks of the audio, and when, and renders it afterwards.
@MainActor private final class RecordingAudio: AudioControlling {
    private enum Command { case play(SoundID), stop(TimeInterval), volume(Double) }
    private var commands: [(time: TimeInterval, command: Command)] = []
    /// When filming began; commands before it apply from the first sample.
    var began: CFTimeInterval?

    func play(_ id: SoundID) { note(.play(id)) }
    func stop(fade: TimeInterval) { note(.stop(fade)) }
    func setVolume(_ v: Double) { note(.volume(v)) }

    private func note(_ command: Command) {
        commands.append((began.map { CACurrentMediaTime() - $0 } ?? 0, command))
    }

    /// Renders `duration` seconds of what was asked through the app's mixer, as a 48 kHz stereo WAV file.
    func render(to url: URL, duration: TimeInterval) throws {
        try? FileManager.default.removeItem(at: url)
        let rate = 48_000.0
        let block = 64
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(block)),
              let channels = buffer.floatChannelData
        else { throw MediaError("no audio format") }
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false,
        ])
        let mixer = Mixer(sampleRate: rate, seed: 1)
        var pending = commands[...]
        var frame = 0
        while Double(frame) / rate < duration {
            while let next = pending.first, next.time <= Double(frame) / rate {
                switch next.command {
                case .play(let id): mixer.play(id)
                case .stop(let fade): mixer.stop(fade: fade)
                case .volume(let v): mixer.setVolume(v)
                }
                pending = pending.dropFirst()
            }
            mixer.render(left: channels[0], right: channels[1], frames: block)
            buffer.frameLength = AVAudioFrameCount(block)
            try file.write(from: buffer)
            frame += block
        }
    }
}

private final class MemorySettings: SettingsStoring {
    var lastSound: String?
    var volume: Double?
    var autoStopMinutes: Int?
}

private struct MediaError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
