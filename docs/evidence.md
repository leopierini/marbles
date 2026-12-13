# The evidence behind the cards

Every word and number on the app's cards lives in [Content/evidence.json](../Content/evidence.json). This page says
where each one comes from. The numbers in square brackets are the `ref` values used in that file.

A card states one finding, the figure that carries it, and what is not known. It never says more than its source
does. The four levels are the only ones the app uses:

| Level | Dots | Meaning here |
|---|:-:|---|
| Strong evidence | ●●●● | Not given to any of the five sounds. |
| Moderate evidence | ●●●○ | A systematic review or meta-analysis of controlled studies supports the finding, within stated limits. |
| Weak evidence | ●●○○ | Few studies, or studies that disagree. |
| No evidence | ○○○○ | No controlled study has shown an effect. |

Almost all of this research was done in laboratories, on tasks lasting minutes. Nobody has shown what happens over a
working day, and no study gives the lowest sound level that works.

## Speech-shaped noise: moderate

- **On the card:** "14 lab studies, 34 tests. Work drops when nearby speech is easy to follow. Steady noise blurs it.
  Not known: whether it helps over a full day."
- **Source:** Haapakangas, Hongisto and Liebl reviewed 14 laboratory studies with 34 tests. Performance starts to fall
  once nearby speech becomes intelligible (a speech transmission index above about 0.21) and is at its worst from
  about 0.44. Tasks that lean on verbal short-term memory suffer most [20].
- **Why this sound:** what disturbs is how well the words can be followed, more than how loud the voices are. A
  steady noise with the spectrum of speech puts its energy exactly where the voices are, so it makes them harder to
  follow at a lower level than white or pink noise would need. The app's noise follows the long-term average speech
  spectrum measured across languages by Byrne and colleagues (1994); the table and its citation are in
  [SpeechSpectrum.swift](../Sources/NoiseKit/DSP/SpeechSpectrum.swift).
- **The tip, "Raise it until voices blur, then stop":** the aim is to lower intelligibility, and more level than
  that adds nothing the review supports.

## White noise: moderate

- **On the card:** "+0.25 with attention problems, −0.21 without (effect size). White noise helps some people and
  costs others. Not known: the lowest level that works. The studies ran for minutes."
- **Source:** the meta-analysis by Nigg and colleagues covers 13 studies of children and young adults with ADHD or
  elevated attention problems. Task performance improved a little with noise (g = 0.249, 95% CI 0.135 to 0.363). In
  the comparison groups without attention problems it got a little worse (g = −0.212, 95% CI −0.355 to −0.069). The
  authors rate the certainty as moderate, note that the tasks were short laboratory tasks, and warn that the lowest
  effective level is unknown [2].

## Pink noise: weak

- **On the card:** "1 of 13 studies used pink noise. Most of what is said about pink noise is borrowed from white.
  Not known: whether it does anything white doesn't."
- **Source:** of the 13 studies in the same meta-analysis, twelve used white noise and one used pink [2].

## Binaural beats: weak

- **On the card:** "+0.40 average gain on memory and attention, small studies. 1,000 people in the largest study,
  where beat listeners scored worse. The studies disagree. Not known: whether there is any effect on sustained
  attention."
- **Sources:** Basu and Banerjee pooled 15 studies with 31 effects and found an average gain of g = 0.40 on memory
  and attention, with mixed results across beat frequencies [62]. Klichowski and colleagues tested 1,000 people at
  home on a reasoning test: those who listened to binaural beats scored worse, whatever they had been told about the
  sound, while silence, a pure tone and classical music made no difference [6].
- **In the app:** a 400 Hz tone in the left ear and a 416 Hz tone in the right, a 16 Hz beat. Through speakers the
  two tones mix in the air before they reach the ears, so the app plays them on headphones only.

## Brown noise: none

- **On the card:** "0 brown-noise studies in the 2024 review. No study has shown that brown noise helps focus. The
  few small tests since found no reliable benefit. Not known: whether it does anything for focus. It does cover low
  rumble."
- **Source:** the 2024 meta-analysis looked for studies of brown noise and found none [2].
- **The small tests since:** an EEG study of 29 people reported minimal effects of brown noise on brain activity at
  rest and while reading (Tamariska et al., 2025, https://doi.org/10.1177/1420326x251332520). A visual attention
  study that included brown noise among its conditions reported benefits for slow music, not for brown noise (De
  Francesco et al., 2025, https://doi.org/10.1111/nyas.70049). A preprint that has not been peer reviewed, with 17
  high school students, found a difference that was not statistically significant.
- **What it is good for:** it is the only one of the three coloured noises with enough energy below 200 Hz to cover
  traffic and ventilation. That is masking, not a claim about focus.

## Silence

With nothing playing the panel says "In a quiet room, probably the best choice". For people without attention
problems, the same meta-analysis found that noise made performance slightly worse [2].

## Sources

- **[2]** Nigg J.T., Bruton A., Kozlowski M.B., Johnstone J.M., Karalunas S.L. (2024). Systematic Review and
  Meta-Analysis: Do White Noise or Pink Noise Help With Task Performance in Youth With Attention-Deficit/Hyperactivity
  Disorder or With Elevated Attention Problems? *Journal of the American Academy of Child & Adolescent Psychiatry*,
  63, 778-788. https://doi.org/10.1016/j.jaac.2023.12.014
- **[6]** Klichowski M., Wicher A., Kruszwicka A., Golebiewski R. (2023). Reverse effect of home-use binaural beats
  brain stimulation. *Scientific Reports*, 13, 11079. https://doi.org/10.1038/s41598-023-38313-4
- **[20]** Haapakangas A., Hongisto V., Liebl A. (2020). The relation between the intelligibility of irrelevant
  speech and cognitive performance: a revised model based on laboratory studies. *Indoor Air*, 30, 1130-1146.
  https://doi.org/10.1111/ina.12726
- **[62]** Basu S., Banerjee B. (2023). Potential of binaural beats intervention for improving memory and attention:
  insights from meta-analysis and systematic review. *Psychological Research*, 87, 951-963.
  https://doi.org/10.1007/s00426-022-01706-7

## Listening level

The app cannot measure the level at your ears. The World Health Organization's guidance on safe listening is to stay
under 80 dB for at most 40 hours a week, and to keep a device below 60% of its maximum volume
(https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening). Background sound
for work is something people leave on for hours, so the lowest level that does the job is the right one.

## Corrections

If a card misstates a study, or a newer study changes the picture, please
[open an issue](https://github.com/leopierini/marbles/issues/new/choose) with a link to the paper. To change a card,
check the study, edit `Content/evidence.json`, update the verified figures in
[EvidenceTests.swift](../Tests/NoiseKitTests/EvidenceTests.swift) and this page.
