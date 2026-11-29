import Foundation

/// Whether a scan may delete records (FR-2.6) — and when it must not believe
/// what it was told about the library.
///
/// A record is the user's accumulated analysis of one photo: hours of Vision
/// work, a feature print, every trait the ranking weighs. Deleting it on the
/// strength of one read of the library is only sound if that read saw the whole
/// library. The scan guards the *access* half of that (FR-1.8: it re-reads the
/// authorization right before it deletes) but access says nothing about the
/// answer, and a read can come back empty or short while authorization still
/// reads as granted — 2026-11-27, a process of this app launched by Xcode's
/// preview machinery against the real container fetched the library, got
/// nothing, and removed all 16,337 analyzed records in one transaction. The next
/// real launch found the whole library again and inserted it from scratch,
/// every record back at "not analyzed". Nothing the user had judged was lost
/// (judgments are keyed apart from the records), but hours of re-examination
/// were, and the app showed an empty library until it was done, which FR-5.2
/// ("a change … never empties what the user sees") and FR-7.1 forbid.
///
/// So a removal that is more than a handful of photos is never taken on one
/// read's word, and never on two reads that do not agree with each other:
///
/// - **Significant** is deliberately low — 25 records and 2% of what the app
///   holds, or a read that returned nothing. A user deleting a few photos is
///   ordinary and is cleaned up at once; anything beyond that is looked at
///   again, because the cost of looking is ten seconds and the cost of being
///   wrong is the whole library's analysis.
/// - The second read is compared with the first. A library whose size changes
///   between two reads ten seconds apart is not a library the scan can reason
///   about, so nothing is removed this time (`readsDisagree`).
/// - A library whose second read is empty while the app holds records is
///   treated as unavailable, not as deleted (`libraryReadsEmpty`) — an emptied library and
///   a library the process cannot see look the same from here, and only one of
///   them is recoverable.
///
/// A hold is never silent (FR-8.12): the scan reports it, and the next scan
/// looks again. A real removal of most of a library still takes effect — on the
/// scan that reads the same smaller library twice.
///
/// Pure and `nonisolated` so the decision can be exercised without Photos.
nonisolated enum OrphanGuard {
    enum Hold: Equatable {
        /// The second read — the one taken after the pause — returned no photos
        /// while records exist. (The first read may have too, or may have seen
        /// part of a library the second finds empty; either way the library
        /// cannot be seen.)
        case libraryReadsEmpty
        /// The two reads returned different libraries.
        case readsDisagree
    }

    enum Decision: Equatable {
        /// Delete the removals.
        case proceed
        /// Do not believe this read yet: read again after a pause.
        case recheck
        /// Delete nothing this time, and say so.
        case hold(Hold)
    }

    /// Whether this many removals out of `recordCount` records is more than the
    /// ordinary clean-up of a few deleted photos.
    static func isSignificant(count: Int, of recordCount: Int) -> Bool {
        count >= Thresholds.scanRemovalSignificantMinimum
            && Double(count) > Thresholds.scanRemovalSignificantFraction * Double(recordCount)
    }

    /// Records whose photo the library no longer has.
    ///
    /// - Parameters:
    ///   - recordCount: records the store holds.
    ///   - orphanCount: records whose photo the latest read did not find.
    ///   - firstTotal: assets the first read returned.
    ///   - secondTotal: assets the second read returned, once there is one.
    static func decide(recordCount: Int, orphanCount: Int, firstTotal: Int, secondTotal: Int?) -> Decision {
        guard orphanCount > 0 else { return .proceed }
        guard firstTotal == 0 || isSignificant(count: orphanCount, of: recordCount) else { return .proceed }
        guard let secondTotal else { return .recheck }
        if secondTotal == 0 { return .hold(.libraryReadsEmpty) }
        return readsAgree(first: firstTotal, second: secondTotal) ? .proceed : .hold(.readsDisagree)
    }

    /// Whether two reads of the library, taken a pause apart, describe the same
    /// library: within `Thresholds.scanReadAgreementMinimum` assets or
    /// `scanReadAgreementFraction` of the larger. A scan whose reads disagree
    /// examined a library that was not holding still, and what it counted is
    /// not an answer.
    static func readsAgree(first: Int, second: Int) -> Bool {
        let tolerance = max(
            Thresholds.scanReadAgreementMinimum,
            Int(Thresholds.scanReadAgreementFraction * Double(max(first, second)))
        )
        return abs(first - second) <= tolerance
    }

    /// Whether this many records, whose photos are still in the library but no
    /// longer read as candidates, should be kept. Edits and a raised
    /// smallest-photo standard are the two real causes; a removal this large
    /// with the standard unmoved is neither.
    static func reclassificationIsUnexplained(recordCount: Int, count: Int, standardMoved: Bool) -> Bool {
        isSignificant(count: count, of: recordCount) && !standardMoved
    }
}
