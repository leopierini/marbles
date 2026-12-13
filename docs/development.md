# Developing Marbles

## Layout

| Path | What's there |
|---|---|
| `Sources/NoiseKit` | Everything that has no window: the generators (`DSP/`), the `Mixer` the audio thread renders from, the `Player` with the app's rules, the output classification and the evidence model. No AppKit, no audio device. |
| `Sources/MarblesApp` | The menu bar app: the audio engine and the output-device monitor (`Audio/`), the status item, panel, shortcut, settings and login item (`Shell/`), and the SwiftUI views (`UI/`). |
| `Content/` | `evidence.json`, every word and number about the sounds, and the code that loads it from the app bundle or the package. |
| `Tests/` | `NoiseKitTests` for the sound and the rules, `MarblesAppTests` for the audio callback, the settings and the panel's gestures. |
| `Scripts/` | Building the app, the checks, the release zip and the README's media. `config.sh` holds the name, bundle identifier and version. |
| `Resources/` | The app icon, written by `Scripts/make-media.sh`: `AppIcon.icns` for macOS 15, and `AppIcon.icon` with a light and a dark version for macOS 26 and later. |

## Build and test

You need Xcode 26 or later. There are no dependencies.

```sh
swift build
swift test                      # everything, including a test that needs the debug build
swift run Marbles               # the menu bar app, without a bundle
Scripts/build-app.sh            # build/Marbles.app: release, Apple silicon and Intel, ad hoc signed
```

Launch at login needs the app bundle. `swift run Marbles --snapshot <folder>` renders the panel's reference states to
PNG files without opening the menu bar item or the audio device.

## Checks

```sh
Scripts/verify.sh
Scripts/check-audio.sh
```

`verify.sh` builds with strict concurrency checks and warnings as errors, runs the release tests and the one
debug-only test, builds the app, and checks that the signed bundle survives a zip round trip and can still render
its screens. `check-audio.sh` renders an hour of each sound offline and fails on a sample that is not finite, a
silent block or a sample at full scale. Neither plays any sound.

The tests never touch your real state: they use in-memory settings, a stand-in for the audio output and for the
clock, and windows that receive local events only. The gesture tests need a graphical session.

What the tests cannot cover is real hardware. Before a release, by hand:

- play each sound through built-in speakers, wired, Bluetooth and USB headphones;
- unplug or disconnect headphones while a sound plays, and check that it stops instead of moving to the speakers;
- check that binaural beats are refused on speakers and play on headphones;
- sleep and wake the Mac around a Stop after deadline;
- press ⌃⌥N with another app in front, and turn Launch at login on and off.

## How the sounds are made

Each sound is generated sample by sample while it plays, with an independent generator for each ear.

- **White:** Gaussian samples, a flat spectrum.
- **Pink and brown:** white noise through a cascade of first-order shelving filters, about one per octave, which
  gives a straight −3 dB (pink) or −6 dB (brown) per octave. Brown is high-passed below 20 Hz, where there is
  nothing to hear and only speaker cones to move.
- **Speech-shaped:** white noise through a 25-band equalizer fitted, when the engine starts, to the long-term
  average speech spectrum of Byrne et al. (1994). See `SpeechSpectrum.swift` for the table and its source.
- **Binaural beats:** a 400 Hz sine in the left ear and a 416 Hz sine in the right.

`GeneratorFactory` then scales every sound to the same A-weighted level, computed exactly from the filters'
response, so switching sounds does not change the loudness. The `Mixer` fades sounds in and out (0.3 s), crossfades
between them at constant power (0.6 s), applies the volume over a 40 dB range and clamps the output.

## Rules the code keeps

- **The app starts silent** and never starts playing by itself. Only a click, a drag or the shortcut plays a sound.
- **No card says more than its source.** Figures on the cards are listed in `EvidenceTests`, so changing one in
  `evidence.json` without checking it fails a test. [evidence.md](evidence.md) records where each comes from.
- **Binaural beats never reach speakers**, and a change of output to speakers stops whatever is playing.
- **The audio thread does not lock, allocate or log.** The main thread and the render callback meet only in three
  atomics inside `Mixer`.
- **Nothing is louder than the reference level.** Every generator is scaled to it, and the mixer clamps.
- **No network requests, no permissions, no dependencies.**
- **UI text never uses "·" or "—" as a separator**: use two labels or a plain sentence.

`swift run Marbles --tune` opens an experimental window for shaping brown noise. Its settings are kept apart and are
read only in that mode.

## The README's media

```sh
brew install ffmpeg gifski
Scripts/make-media.sh
```

This runs `MediaRecorderTests`, which hosts the app's real panel in a window placed outside every screen, drives it
with local mouse events and films what the window shows. The player runs on a stand-in that makes no sound and notes
each command, and the clip's sound is rendered afterwards by the same `Mixer` the app plays through. The script then
encodes the GIFs and `demo.mp4` into `docs/media`, and writes the app icon, which is drawn by the same views, to
`Resources`. Run it again after changing how the panel looks or moves.

## Releasing

Set `VERSION` in `Scripts/config.sh`, commit, then:

```sh
Scripts/verify.sh
Scripts/check-audio.sh
Scripts/release.sh
```

`release.sh` writes `build/Marbles-<version>.zip` and its SHA-256. Attach both to a GitHub release. The app is ad hoc
signed and not notarized, so the release notes should repeat the first-open steps from the README.
