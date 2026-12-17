import Foundation

/// The matching sound as the matching screen sets it. `levelDBFS` is the RMS
/// of the mono signal before panning. `ToneGenerator` clamps every value; this
/// type only carries them.
struct ToneSignal: Equatable {
    var kind: ToneKind
    var frequencyHz: Double
    var levelDBFS: Double
    var ear: Ear
}
