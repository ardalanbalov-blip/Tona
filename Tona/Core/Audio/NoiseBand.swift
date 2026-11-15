import Foundation

/// The masking noise band that `ShapedNoiseLayer` plays: its centre (Hz), its
/// width (octaves), its level (dBFS RMS of the mono band before panning) and
/// the ear it plays in.
struct NoiseBand: Equatable {
    var centerHz: Double
    var widthOctaves: Double
    var levelDBFS: Double
    var ear: Ear
}

extension NoiseBand {
    /// The band for a matched profile, in the profile's ear.
    ///
    /// The centre is the matched frequency; for Sus, whose sound lies above its
    /// lower edge (`ToneGenerator` plays it from `max(hissLowerEdgeHz,
    /// frequencyHz)` up), the centre is that edge × √2, half an octave above
    /// it. The level is the matched level plus `offsetDB` (the "Styrka" setting
    /// plus the mode's offset; a value that is not a number becomes the
    /// setting's default), held under `SoundSafety.layerCeilingDBFS`. The width
    /// is clamped to `SoundSettings.bandWidthRange`.
    static func from(_ profile: TinnitusProfile, offsetDB: Double, widthOctaves: Double) -> NoiseBand {
        let defaults = SoundSettings()
        // A frequency that is not a number becomes the standard profile's 4 kHz.
        let frequency = profile.frequencyHz.isNaN
            ? 4_000
            : min(ToneGenerator.maximumHz, max(ToneGenerator.minimumHz, profile.frequencyHz))
        let center = profile.kind == .hiss
            ? max(ToneGenerator.hissLowerEdgeHz, frequency) * 2.0.squareRoot()
            : frequency
        let offset = offsetDB.isFinite ? offsetDB : defaults.bandOffsetDB
        let range = SoundSettings.bandWidthRange
        let width = widthOctaves.isNaN
            ? defaults.bandWidthOctaves
            : min(range.upperBound, max(range.lowerBound, widthOctaves))
        return NoiseBand(centerHz: center, widthOctaves: width,
                         levelDBFS: SoundSafety.clampedLayer(profile.levelDBFS + offset), ear: profile.ear)
    }
}
