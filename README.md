<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/icon-dark.png">
    <img src="docs/media/icon-light.png" alt="Marbles' app icon: a striped glass marble resting in a round hollow" width="112">
  </picture>
</p>

<h1 align="center">Marbles</h1>

<p align="center">
  <b>A free, open-source Mac menu bar app with five focus sounds, and the research behind each one.</b><br>
  Put a marble in the well to play it. Tap its evidence level to see what the studies found, and what they didn't.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-black.svg" alt="macOS 15 or later">
  <a href="https://github.com/leopierini/marbles/releases/latest"><img src="https://img.shields.io/github/v/release/leopierini/marbles" alt="Latest release"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/demo-dark.gif">
    <img src="docs/media/demo-light.gif" alt="Marbles' demo, about 30 seconds: the panel starts on Silence; marbles are clicked one at a time and roll into the well, playing speech-shaped, pink and white noise and binaural beats, each with its name, a one-line description and its evidence level; the brown marble is dragged into the well; a tap on No evidence opens brown noise's card, which says no study has shown that brown noise helps focus; the volume is raised and a click on the marble in the well stops it" width="368">
  </picture>
</p>

<p align="center">
  <a href="docs/media/demo.mp4"><b>Hear it: the same tour with sound</b></a>
</p>

Most focus-sound apps promise more than the research supports. Marbles plays five sounds and tells you plainly how
much evidence each one has, from moderate (steady noise against nearby voices) to none (brown noise). It starts
silent, and says that in a quiet room silence is probably the best choice.

Every sound is generated on your Mac as it plays: no recordings, no loops, no downloads. There is no account, no
analytics and no third-party code.

**[Download the latest release](https://github.com/leopierini/marbles/releases/latest)** · [Install](#install) ·
[The evidence](docs/evidence.md)

## The five sounds

| | Sound | Good for | Evidence |
|:-:|---|---|---|
| <img src="docs/media/marble-speech-shaped.png" alt="" width="48"> | **Speech-shaped noise** | Covering nearby voices | **Moderate.** Work drops when nearby speech is easy to follow, and steady noise blurs it (14 lab studies, 34 tests). Not known: whether it helps over a full day. |
| <img src="docs/media/marble-white.png" alt="" width="48"> | **White noise** | People who drift easily | **Moderate.** It helps a little with attention problems (effect size +0.25) and costs a little without them (−0.21). Not known: the lowest level that works. |
| <img src="docs/media/marble-pink.png" alt="" width="48"> | **Pink noise** | A softer white | **Weak.** Only 1 of the 13 studies used pink noise. Most of what is said about it is borrowed from white. |
| <img src="docs/media/marble-binaural.png" alt="" width="48"> | **Binaural beats** | Trying them for yourself, with headphones | **Weak.** The studies disagree: small ones average a gain (+0.40), and in the largest, with 1,000 people, beat listeners scored worse. |
| <img src="docs/media/marble-brown.png" alt="" width="48"> | **Brown noise** | Covering traffic and ventilation rumble | **None.** No study has shown that brown noise helps focus. |

These are the app's own words. [docs/evidence.md](docs/evidence.md) lists every number with the paper it comes from.
If a card misstates a study, please [open an issue](https://github.com/leopierini/marbles/issues).

## Features

### Marbles, not menus

Click a marble, or drag it into the well, and its sound fades in. Click the marble in the well, or drag it out, to
stop. Picking another marble crossfades to it. The marbles are also buttons for the keyboard and VoiceOver, and the
motion steps aside when Reduce Motion is on.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/clip-marbles-dark.gif">
    <img src="docs/media/clip-marbles-light.gif" alt="The white marble is clicked and rolls into the well as white noise starts; the brown marble is dragged into the well and takes its place, then dragged back to the tray, which stops the sound" width="300">
  </picture>
</p>

### A card for every claim

The line under each sound says how strong its evidence is. Tap it for the card: the number that matters, the finding
in one sentence, what is still not known, and the paper. **Read the paper** opens it in your browser.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/cards-dark.png">
    <img src="docs/media/cards-light.png" alt="Three evidence cards. Speech-shaped noise, moderate evidence: 14 lab studies, 34 tests; work drops when nearby speech is easy to follow. White noise, moderate evidence: effect size +0.25 with attention problems, −0.21 without. Brown noise, no evidence: 0 brown-noise studies in the 2024 review" width="880">
  </picture>
</p>

### Binaural beats only through headphones

A binaural beat exists only between your ears: one tone goes to the left (400 Hz), a slightly different one to the
right (416 Hz). Through speakers the two mix in the air and the effect is gone, so Marbles won't play them on
speakers and tells you why.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/clip-headphones-dark.gif">
    <img src="docs/media/clip-headphones-light.gif" alt="With pink noise playing on speakers, a click on the binaural marble shows Needs headphones and pink noise keeps playing; once headphones are connected, the same click plays binaural beats, with the line Studies disagree. Headphones on" width="300">
  </picture>
</p>

### Careful with your ears, and with the room

- **Unplug your headphones and the sound stops.** When the output changes to speakers, playback stops instead of
  landing on the room.
- **The volume is the app's own**, separate from the Mac's. If the Mac's volume is high on headphones, Marbles
  suggests lowering that one and raising its own.
- **All five sounds play at the same loudness**, matched on the A-weighted scale that follows how the ear hears, so
  switching never surprises you.

### The rest

- **Stop after** 25, 45 or 90 minutes, with a ten-second fade. Right-click the menu bar icon to set it.
- **⌃⌥N from anywhere** plays or stops the last sound. It needs no Accessibility or Input Monitoring permission.
- **Launch at login**, and a **Sources** menu with every cited paper, in the same right-click menu.
- **Light and dark**, following your Mac.

## Install

1. Download `Marbles-<version>.zip` from the [latest release](https://github.com/leopierini/marbles/releases/latest)
   and unzip it.
2. Move **Marbles.app** to your Applications folder.
3. Open it. Marbles is not notarized by Apple (that needs a paid developer account), so the first time macOS refuses
   to open it. Then either:
   - open **System Settings › Privacy & Security**, scroll down to the message about Marbles, click **Open Anyway**
     and confirm; or
   - run `xattr -dr com.apple.quarantine /Applications/Marbles.app` in Terminal, then open it normally.

Each release lists the zip's SHA-256, so you can check your download with `shasum -a 256 Marbles-<version>.zip`. To
update, download the new zip and replace the app: your settings are kept.

Marbles lives in the menu bar, not in the Dock: look for a small hollow circle at the top of the screen. It fills in
while a sound plays.

## Using it

| To | Do this |
| --- | --- |
| Open or close the panel | Click the circle in the menu bar. Escape and a click outside also close it. |
| Play or switch | Click a marble in the tray, or drag it into the well. |
| Stop | Click the marble in the well, or drag it out. |
| Play or stop the last sound | Press ⌃⌥N anywhere. |
| Change the volume | Click or drag the groove at the bottom. |
| Read the research | Click the evidence level under the sound's name. |
| Set a timer, launch at login, see the sources, quit | Right-click the circle in the menu bar. |

The last sound, the volume and the timer are remembered. If you see **Audio unavailable**, check the output in System
Settings, then pick a marble again.

## Privacy and safety

- **Nothing leaves your Mac.** Marbles makes no network requests. Opening a paper hands its link to your browser.
- **No special permissions.** No microphone, no Accessibility, no Input Monitoring.
- **It can't measure the level at your ears.** Keep it as low as does the job: the studies ran for minutes, and
  nobody has measured the lowest level that works. For speech-shaped noise the card's advice is to raise it until
  voices blur, then stop.
- **It is not a medical device** and makes no claim to treat anything. The cards summarize published studies.

## Requirements

- macOS 15 Sequoia or later, on Apple silicon or Intel.
- Marbles is developed and tested on Apple silicon and the latest macOS. If something breaks on an Intel Mac or an
  older version, please [open an issue](https://github.com/leopierini/marbles/issues).

## Build from source

You need Xcode 26 or later. There are no dependencies.

```sh
git clone https://github.com/leopierini/marbles.git && cd marbles
Scripts/build-app.sh
open build/Marbles.app
```

`swift run Marbles` also works while developing, without the app bundle. The [development guide](docs/development.md)
explains the layout, the tests, how the sounds are made and how the images on this page are recorded.

## Why Marbles?

Brown noise is everywhere and has no study behind it. Binaural beats are sold as focus in a file, and in the largest
study the people listening to them scored worse. Marbles is the sounds without the promises: it plays what you like,
says what is known about it in one line, and admits when the answer is "nothing yet".

## Contributing and support

Bug reports and ideas are welcome in [Issues](https://github.com/leopierini/marbles/issues). Read
[CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request, and [SECURITY.md](SECURITY.md) to report a
vulnerability privately.

## License

Marbles is released under the [MIT License](LICENSE).
