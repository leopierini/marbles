// Temporary: brown tuning. This whole file is a throwaway tool for matching the brown noise to a reference by ear;
// it is opened only by `--tune` and is deleted once the chosen values are frozen into `BrownTuning.standard`. The
// app's design rules do not apply to it: it is built from standard controls, for clarity.

import AppKit
import NoiseKit
import SwiftUI

/// The window "Brown tuning", shown in addition to the menu bar app when it is launched with `--tune`.
@MainActor final class TuningWindowController {
    private let window: NSWindow

    init(player: Player, audio: AudioOutput) {
        let model = TuningModel(audio: audio, defaults: .standard)
        window = NSWindow(contentViewController: NSHostingController(rootView: TuningView(model: model, player: player)))
        window.title = "Brown tuning"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        // The app has no Dock icon and may not be active: show the window all the same.
        window.orderFrontRegardless()
    }
}

/// What the window's controls hold, kept in `UserDefaults` under `tuning.brown` so it reopens where it was left.
/// The low-pass corner is kept while "Cut the highs" is off, so ticking it again brings it back.
struct TuningValues: Equatable {
    var cutHighs = false
    var cutAboveHz = 2000.0
    var steep = true
    var rumbleHz = 20.0
    var width = 1.0
    var loudnessDB = 0.0

    static let defaultsKey = "tuning.brown"

    var tuning: BrownTuning {
        BrownTuning(lowPassHz: cutHighs ? cutAboveHz : nil, lowPassPoles: steep ? 2 : 1, highPassHz: rumbleHz,
                    width: width, trimDB: loudnessDB)
    }

    init() {}

    init(loadingFrom defaults: UserDefaults) {
        guard let saved = defaults.dictionary(forKey: Self.defaultsKey) else { return }
        cutHighs = saved["cutHighs"] as? Bool ?? cutHighs
        if let value = saved["cutAboveHz"] as? Double, BrownTuning.lowPassRange.contains(value) { cutAboveHz = value }
        steep = saved["steep"] as? Bool ?? steep
        if let value = saved["rumbleHz"] as? Double, BrownTuning.highPassRange.contains(value) { rumbleHz = value }
        if let value = saved["width"] as? Double, BrownTuning.widthRange.contains(value) { width = value }
        if let value = saved["loudnessDB"] as? Double, BrownTuning.trimRange.contains(value) { loudnessDB = value }
    }

    func save(to defaults: UserDefaults) {
        defaults.set(["cutHighs": cutHighs, "cutAboveHz": cutAboveHz, "steep": steep, "rumbleHz": rumbleHz,
                      "width": width, "loudnessDB": loudnessDB], forKey: Self.defaultsKey)
    }
}

/// Holds the values and applies them: `.textbook` while comparing, the values otherwise. Comparing never changes or
/// saves the values.
@MainActor final class TuningModel: ObservableObject {
    @Published var values: TuningValues
    @Published var comparing = false {
        didSet { apply() }
    }

    private let audio: AudioOutput
    private let defaults: UserDefaults

    init(audio: AudioOutput, defaults: UserDefaults) {
        self.audio = audio
        self.defaults = defaults
        values = TuningValues(loadingFrom: defaults)
        apply()
    }

    /// Saves the values and puts them into effect.
    func commit() {
        values.save(to: defaults)
        apply()
    }

    private func apply() {
        let tuning = comparing ? .textbook : values.tuning
        FileHandle.standardError.write(Data("[tune] applying \(tuning.summary)\n".utf8))
        audio.applyBrownTuning(tuning)
    }

    func copySummary() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(values.tuning.summary, forType: .string)
    }
}

/// The "Cut above" slider moves through 200 Hz ... 20 kHz on a logarithmic scale, so every octave takes the same
/// travel. Values are rounded as they are shown: to 10 Hz below 1 kHz, to 0.1 kHz below 10 kHz, to 1 kHz above.
enum CutAboveScale {
    static let lowest = BrownTuning.lowPassRange.lowerBound
    static let highest = BrownTuning.lowPassRange.upperBound

    static func hertz(atPosition t: Double) -> Double {
        rounded(lowest * pow(highest / lowest, t))
    }

    static func position(ofHertz hz: Double) -> Double {
        log(hz / lowest) / log(highest / lowest)
    }

    static func rounded(_ hz: Double) -> Double {
        let step = hz < 1000 ? 10.0 : hz < 10_000 ? 100 : 1000
        return min(max((hz / step).rounded() * step, lowest), highest)
    }

    static func label(_ hz: Double) -> String {
        if hz < 1000 { return "\(Int(hz)) Hz" }
        return hz < 10_000 ? String(format: "%.1f kHz", hz / 1000) : String(format: "%.0f kHz", hz / 1000)
    }
}

private struct TuningView: View {
    @ObservedObject var model: TuningModel
    @ObservedObject var player: Player

    var body: some View {
        Form {
            Section {
                Button(player.playing == .brown ? "Stop" : "Play tuned brown") { player.tap(.brown) }
                Toggle("Compare: plain brown (no tuning)", isOn: $model.comparing).toggleStyle(.checkbox)
            }
            Section {
                Toggle("Cut the highs", isOn: committing(\.cutHighs)).toggleStyle(.checkbox)
                LabeledSlider(title: "Cut above", value: cutAbovePosition, range: 0...1, rounding: { $0 },
                              label: CutAboveScale.label(model.values.cutAboveHz), onRelease: model.commit)
                    .disabled(!model.values.cutHighs)
                Picker("Slope", selection: committing(\.steep)) {
                    Text("Gentle").tag(false)
                    Text("Steep").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(!model.values.cutHighs)
            }
            Section {
                LabeledSlider(title: "Rumble cut", value: $model.values.rumbleHz, range: BrownTuning.highPassRange, rounding: { $0.rounded() },
                              label: "\(Int(model.values.rumbleHz.rounded())) Hz", onRelease: model.commit)
                LabeledSlider(title: "Width", value: $model.values.width, range: BrownTuning.widthRange, rounding: { ($0 * 100).rounded() / 100 },
                              label: String(format: "%.2f", model.values.width), onRelease: model.commit,
                              minimumLabel: "same in both ears", maximumLabel: "independent")
                LabeledSlider(title: "Loudness", value: $model.values.loudnessDB, range: BrownTuning.trimRange, rounding: { ($0 * 2).rounded() / 2 },
                              label: String(format: "%+.1f dB", model.values.loudnessDB), onRelease: model.commit)
            }
            Section {
                Text(model.values.tuning.summary)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                Button("Copy values") { model.copySummary() }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize()
    }

    /// A binding for a checkbox or picker, which applies and saves at once.
    private func committing(_ keyPath: WritableKeyPath<TuningValues, Bool>) -> Binding<Bool> {
        Binding(get: { model.values[keyPath: keyPath] },
                set: { model.values[keyPath: keyPath] = $0; model.commit() })
    }

    /// The slider position of the "Cut above" corner; moving it sets the corner, rounded as shown.
    private var cutAbovePosition: Binding<Double> {
        Binding(get: { CutAboveScale.position(ofHertz: model.values.cutAboveHz) },
                set: { model.values.cutAboveHz = CutAboveScale.hertz(atPosition: $0) })
    }
}

/// A slider with its title and current value. The value is rounded by `rounding` as it moves (a stepped slider would
/// draw a tick mark per step); the value shown follows the knob. `onRelease` runs when the knob is let go, and also
/// after a change made without dragging (keyboard or accessibility), so every change is applied once.
private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let rounding: (Double) -> Double
    let label: String
    let onRelease: () -> Void
    var minimumLabel: String?
    var maximumLabel: String?

    @State private var dragging = false

    var body: some View {
        LabeledContent(title) {
            HStack {
                if let minimumLabel { Text(minimumLabel).foregroundStyle(.secondary) }
                slider.frame(minWidth: 160)
                if let maximumLabel { Text(maximumLabel).foregroundStyle(.secondary) }
                Text(label).monospacedDigit().frame(width: 72, alignment: .trailing)
            }
        }
    }

    private var slider: some View {
        let tracked = Binding(get: { value }, set: { value = rounding($0); if !dragging { onRelease() } })
        return Slider(value: tracked, in: range, onEditingChanged: editingChanged)
    }

    private func editingChanged(_ editing: Bool) {
        dragging = editing
        if !editing { onRelease() }
    }
}
