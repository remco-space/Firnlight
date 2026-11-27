import Foundation

/// Whether a scan may delete the records of photos it did not find in the
/// library (FR-2.6) — and when it must not believe its own fetch.
///
/// A record is the user's accumulated analysis of one photo: hours of Vision
/// work, a feature print, every trait the ranking weighs. Deleting it on the
/// strength of one fetch is only sound if that fetch saw the whole library. The
/// scan guards the *access* half of that (FR-1.8: it re-reads the
/// authorization right before it deletes) but not the *answer* half, and a
/// fetch can come back empty or short while authorization still reads as
/// granted — 2026-11-27, a freshly built binary's first launch against a real
/// 16,337-photo library: the fetch returned nothing, the "orphan" cleanup read
/// every record as belonging to a deleted photo, and all 16,337 were removed in
/// one transaction. The next launch found the whole library again and inserted
/// it from scratch, every record back at "not analyzed". Nothing the user had
/// judged was lost (judgments are keyed apart from the records), but hours of
/// re-examination were — and the app showed an empty library until it was done,
/// which FR-5.2 ("a change … never empties what the user sees") and FR-7.1
/// forbid.
///
/// So a deletion that would remove most of what the app holds is not taken on
/// one fetch's word. It is looked at again, after a pause, with a fresh fetch;
/// and a library that *still* reads as empty while the app holds records is
/// treated as unavailable, not as deleted, and nothing is removed. A real
/// removal of most of a library (the user deleting it, a different library
/// being opened) still takes effect — on the scan that sees it twice.
///
/// Pure and `nonisolated` so the decision can be exercised without Photos.
nonisolated enum OrphanGuard {
    enum Decision: Equatable {
        /// Delete the orphans.
        case proceed
        /// Do not believe this fetch yet: fetch again after a pause and decide
        /// on that.
        case recheck
        /// Delete nothing: the library reads as unavailable, not as emptied.
        case hold
    }

    /// - Parameters:
    ///   - recordCount: records the store holds.
    ///   - orphanCount: records whose photo this fetch did not find.
    ///   - fetchedTotal: assets this fetch returned.
    ///   - isRecheck: whether this decision is on the second, fresh fetch.
    static func decide(recordCount: Int, orphanCount: Int, fetchedTotal: Int, isRecheck: Bool) -> Decision {
        guard orphanCount > 0 else { return .proceed }
        let libraryReadsEmpty = fetchedTotal == 0
        let mostlyGone = orphanCount >= Thresholds.scanMassRemovalMinimum
            && Double(orphanCount) > Thresholds.scanMassRemovalFraction * Double(recordCount)
        guard libraryReadsEmpty || mostlyGone else { return .proceed }
        guard isRecheck else { return .recheck }
        // Seen twice. An empty library with records still in the store is a
        // library the app cannot see, whatever authorization says; anything
        // else is the library really having changed.
        return libraryReadsEmpty ? .hold : .proceed
    }
}
