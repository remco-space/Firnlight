import Foundation
import SwiftData

/// What this device has done to its analysis because of the user's standards:
/// how many times they changed what the app makes of a photo, and the values
/// the library was last examined under (`Adjustments.analysisGeneration`).
///
/// Held in the **local store**, beside the `PhotoRecord`s it describes, and not
/// in `UserDefaults`: each record carries the analysis version it was examined
/// under, and the generation is half of that version. If the two could be
/// separated — preferences lost or reset while the records survive — the app
/// would serve a version no record carries and show an empty library until the
/// whole of it was re-examined (FR-5.2: a change in understanding never empties
/// what the user sees). One store, one truth. Deliberately *not* in the
/// judgments store: it describes this device's records and means nothing on
/// another.
///
/// One row. Every attribute defaulted, as everything SwiftData persists here is.
@Model
final class AnalysisStateRecord {
    var generation: Int = 0
    /// `Adjustments`' fingerprint of the analysis standards the library was
    /// last examined under; nil until the user first changes one.
    var fingerprint: String?

    init(generation: Int, fingerprint: String?) {
        self.generation = generation
        self.fingerprint = fingerprint
    }
}
