/// The long-term average speech spectrum the speech-shaped noise follows: the "combined" (universal) LTASS of
/// Byrne et al. (1994), Table II, one-third-octave band levels in dB SPL for speech normalised to an overall level
/// of 70 dB SPL and averaged across the study's samples of talkers (Arabic excluded). In that column the 63-160 Hz
/// bands are the male values and the bands above are the mean of the male and female values.
///
/// Only the shape is used: `GeneratorFactory` sets the absolute level. Moore et al. (2008) found the values above
/// 8 kHz probably raised by microphone and recording noise, so the shape is checked from 125 Hz to 8 kHz.
public enum SpeechSpectrum {
    /// Nominal one-third-octave centre frequencies in hertz, as printed in the table.
    public static let centers: [Double] = [
        63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630, 800, 1000,
        1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000, 12500, 16000,
    ]

    /// Band levels in dB SPL, one per entry of `centers`.
    public static let levelsDB: [Double] = [
        38.6, 43.5, 54.4, 57.7, 56.8, 60.2, 60.3, 59.0, 62.1, 62.1, 60.5, 56.8, 53.7,
        53.0, 52.0, 48.7, 48.1, 46.8, 45.6, 44.5, 44.3, 43.7, 43.4, 41.3, 40.7,
    ]

    public static let citation = """
        Byrne, D., Dillon, H., Tran, K., Arlinger, S., Wilbraham, K., Cox, R., Hagerman, B., Hetu, R., Kei, J., \
        Lui, C., Kiessling, J., Kotby, M. N., Nasser, N. H. A., El Kholy, W. A. H., Nakanishi, Y., Oyer, H., \
        Powell, R., Stephens, D., Meredith, R., Sirimanna, T., Tavartkiladze, G., Frolenkov, G. I., Westerman, S., \
        & Ludvigsen, C. (1994). An international comparison of long-term average speech spectra. \
        The Journal of the Acoustical Society of America, 96(4), 2108-2120. https://doi.org/10.1121/1.410152. \
        Combined (universal) LTASS, Table II, one-third-octave band levels at 70 dB SPL overall. \
        The original article is behind a paywall; the values were read in two reproductions of Table II that agree \
        to the last digit: the openMHA hearing-aid software (HörTech gGmbH, file \
        mha/tools/mfiles/LTASS_speech_level_in_frequency_bands.m, github.com/HoerTech-gGmbH/openMHA) and the \
        ci-psychophysics-data repository (github.com/mi-rae-lab/ci-psychophysics-data, file \
        verification/lean4/srd/WowSRD-Lean/js/ltass.js, transcribed from the article's PDF with its male and female \
        columns). They were checked against a peer-reviewed reproduction of the male and female columns: \
        Moore, B. C. J., Stone, M. A., Füllgrabe, C., Glasberg, B. R., & Puria, S. (2008). Ear and Hearing, 29(6), \
        907-922, Table 1, https://doi.org/10.1097/AUD.0b013e31818246f6, whose spectrum levels at 65 dB SPL agree \
        with them within 0.07 dB from 125 Hz to 8 kHz once converted to band levels at 70 dB SPL.
        """
}
