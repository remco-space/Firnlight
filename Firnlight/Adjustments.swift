import CoreGraphics
import Foundation
import SwiftData
import os

/// A numeric line the app draws about photos, in the user's own terms (FR-11.1).
///
/// The *shipped* value of every case is the constant `Thresholds` holds, with
/// its rationale and tuning history; nothing here restates a number, and the
/// range each may be moved across lives there too (`Thresholds.adjustable…`).
/// What this type adds is what the settings need to show it honestly: how to
/// say the value in words, and what moving it sets in motion (`Consequence`) —
/// FR-8.13's "before the act". The lines that are *sets of labels* rather than
/// numbers are `LabelSet`.
///
/// The set is deliberately the lines that decide something *about a photo*:
/// what is considered (FR-2.1), what is set aside (FR-3.1), what counts as the
/// same shot (FR-4.2), where a photo is said to be (FR-5.14), how readily the
/// album trades rank for variety and how it is ordered (FR-6.1, FR-6.2). What
/// governs how the app works rather than what it decides about photos — pace,
/// battery and network care, the interface, how it learns, the desktop shape —
/// is not here, by FR-11.1's own exclusion. A new line the app draws is a new
/// case: adding one here is what makes it appear in Settings, which is the only
/// place FR-11.1 allows it to live.
///
/// Raw values are persisted (`AdjustmentRecord.key`) and travel between
/// devices (FR-9.1), so cases may be added but a raw value is never renamed.
nonisolated enum Standard: String, CaseIterable, Identifiable, Sendable {
    // What is worth considering (FR-2.1)
    case minimumWidth
    // What is set aside (FR-3.1)
    case personSize
    case crowdSize
    case personConfidence
    case peopleLabelConfidence
    case peopleLabelCorroborated
    case bodyCorroboration
    case natureConfidence
    case outdoorCorroboration
    case flawQuality
    case smudgeConfidence
    // What counts as the same shot (FR-4.2)
    case sameShotDistance
    // Where a photo is said to be (FR-5.14)
    case placeTownDistance
    case placeLandscapeDistance
    case placeRegionDistance
    // How the album trades rank for variety, and is ordered (FR-6.1, FR-6.2)
    case varietyTolerance
    case varietySimilarity
    case orderingWindow

    var id: String { rawValue }

    /// What moving a standard sets in motion, ordered by how much work it is.
    /// The settings name the heaviest consequence among a pending change's
    /// standards before it is applied (FR-11.1, FR-8.13).
    enum Consequence: Int, Comparable, Sendable {
        /// Only how photos are ordered, grouped or picked: live, at once, in
        /// the grid and duels; the album at the next sync (FR-6.10).
        case reorder
        /// Where every located photo is said to be is worked out again, from
        /// the app's own map data and with no photo re-examined; the ranking
        /// follows once that is done.
        case reresolve
        /// Which photos the library admits: the library is looked over again
        /// and photos that now qualify are examined.
        case refind
        /// What the app made of each photo changes: the whole library is
        /// re-examined in the background (FR-5.2).
        case reexamine

        static func < (lhs: Consequence, rhs: Consequence) -> Bool { lhs.rawValue < rhs.rawValue }

        /// What applying a change with this consequence sets in motion, said
        /// to the user before they commit to it (FR-11.1, FR-8.13).
        var explanation: String {
            switch self {
            case .reexamine:
                "Firnlight will re-examine your whole library in the background. Until it has caught up it keeps showing what it already has, nothing you have judged is touched, and the album follows at your next sync."
            case .refind:
                "Firnlight will look over your library again to admit or drop photos at the new size, and examine any it newly admits. Nothing you have judged is touched, and the album follows at your next sync."
            case .reresolve:
                "Firnlight will work out again where each of your located photos is, from its own map data, without re-examining any photo. The ranking follows when that is done, and the album at your next sync."
            case .reorder:
                "The grid, the duels and the Export preview change at once. The album follows at your next sync."
            }
        }
    }

    enum Section: Int, CaseIterable, Identifiable, Sendable {
        case considered, setAside, sameShot, places, variety
        var id: Int { rawValue }

        var title: String {
            switch self {
            case .considered: "What counts as a candidate"
            case .setAside: "What is set aside"
            case .sameShot: "What counts as the same shot"
            case .places: "How far a photo may lie from a place"
            case .variety: "How the album trades rank for variety"
            }
        }
    }

    var section: Section {
        switch self {
        case .minimumWidth: .considered
        case .personSize, .crowdSize, .personConfidence, .peopleLabelConfidence,
             .peopleLabelCorroborated, .bodyCorroboration, .natureConfidence,
             .outdoorCorroboration, .flawQuality, .smudgeConfidence: .setAside
        case .sameShotDistance: .sameShot
        case .placeTownDistance, .placeLandscapeDistance, .placeRegionDistance: .places
        case .varietyTolerance, .varietySimilarity, .orderingWindow: .variety
        }
    }

    var consequence: Consequence {
        switch self {
        case .minimumWidth: .refind
        case .placeTownDistance, .placeLandscapeDistance, .placeRegionDistance: .reresolve
        case .sameShotDistance, .varietyTolerance, .varietySimilarity, .orderingWindow: .reorder
        default: .reexamine
        }
    }

    /// The value the app ships with — read straight off `Thresholds`.
    var shipped: Double {
        switch self {
        case .minimumWidth: Double(Thresholds.minimumCandidatePixelWidth)
        case .personSize: Double(Thresholds.personProminenceHeight)
        case .crowdSize: Double(Thresholds.crowdFaceCount)
        case .personConfidence: Double(Thresholds.humanConfidenceThreshold)
        case .peopleLabelConfidence: Double(Thresholds.peopleLabelConfidenceThreshold)
        case .peopleLabelCorroborated: Double(Thresholds.corroboratedPeopleLabelThreshold)
        case .bodyCorroboration: Double(Thresholds.corroboratedHumanConfidenceThreshold)
        case .natureConfidence: Double(Thresholds.natureConfidenceThreshold)
        case .outdoorCorroboration: Double(Thresholds.outdoorCorroborationThreshold)
        case .flawQuality: Double(Thresholds.severelyFlawedAestheticsScore)
        case .smudgeConfidence: Double(Thresholds.lensSmudgeConfidenceThreshold)
        case .sameShotDistance: Double(Thresholds.nearDuplicateDistance)
        case .placeTownDistance: Thresholds.placeGazetteerMaxDistanceDegrees
        case .placeLandscapeDistance: Thresholds.landscapeGazetteerMaxDistanceDegrees
        case .placeRegionDistance: Thresholds.regionGazetteerMaxDistanceDegrees
        case .varietyTolerance: Double(Thresholds.albumMixScoreTolerance)
        case .varietySimilarity: Double(Thresholds.albumMixQualitativeSimilarityDistance)
        case .orderingWindow: Double(Thresholds.albumDiversityWindow)
        }
    }

    /// How far the control may be moved — `Thresholds`' own range.
    var range: ClosedRange<Double> {
        switch self {
        case .minimumWidth: Thresholds.adjustableMinimumWidthRange
        case .personSize: Thresholds.adjustablePersonSizeRange
        case .crowdSize: Thresholds.adjustableCrowdSizeRange
        case .personConfidence: Thresholds.adjustablePersonConfidenceRange
        case .peopleLabelConfidence: Thresholds.adjustablePeopleLabelConfidenceRange
        case .peopleLabelCorroborated: Thresholds.adjustablePeopleLabelCorroboratedRange
        case .bodyCorroboration: Thresholds.adjustableBodyCorroborationRange
        case .natureConfidence: Thresholds.adjustableNatureConfidenceRange
        case .outdoorCorroboration: Thresholds.adjustableOutdoorCorroborationRange
        case .flawQuality: Thresholds.adjustableFlawQualityRange
        case .smudgeConfidence: Thresholds.adjustableSmudgeConfidenceRange
        case .sameShotDistance: Thresholds.adjustableSameShotDistanceRange
        case .placeTownDistance: Thresholds.adjustablePlaceTownDistanceRange
        case .placeLandscapeDistance: Thresholds.adjustablePlaceLandscapeDistanceRange
        case .placeRegionDistance: Thresholds.adjustablePlaceRegionDistanceRange
        case .varietyTolerance: Thresholds.adjustableVarietyToleranceRange
        case .varietySimilarity: Thresholds.adjustableVarietySimilarityRange
        case .orderingWindow: Thresholds.adjustableOrderingWindowRange
        }
    }

    var step: Double {
        switch self {
        case .minimumWidth: Thresholds.adjustablePixelStep
        case .crowdSize, .orderingWindow: Thresholds.adjustableCountStep
        case .placeTownDistance, .placeLandscapeDistance, .placeRegionDistance: Thresholds.adjustableDegreeStep
        default: Thresholds.adjustableFractionStep
        }
    }

    /// The range the control actually spans: `range` trimmed to the grid whose
    /// origin is the *shipped* value. A grid anchored anywhere else cannot
    /// land on the shipped value (3,264 px is not a multiple of 100 from
    /// 1,000), and a control that cannot return to the shipped value cannot
    /// show that a standard no longer differs from it (FR-11.1).
    var sliderRange: ClosedRange<Double> {
        let low = shipped + ((range.lowerBound - shipped) / step).rounded(.up) * step
        let high = shipped + ((range.upperBound - shipped) / step).rounded(.down) * step
        return low...high
    }

    /// Puts any number on the control's grid, with the shipped value — and
    /// only it — returned *exactly*. Every comparison in the app between a
    /// standard's value and its shipped value therefore compares like with
    /// like: a value dragged back onto the shipped mark is bit-for-bit the
    /// shipped value, never a Double that merely prints like it.
    func clamped(_ value: Double) -> Double {
        let steps = ((value - shipped) / step).rounded()
        guard steps != 0 else { return shipped }
        let snapped = shipped + steps * step
        return min(max(snapped, sliderRange.lowerBound), sliderRange.upperBound)
    }

    var title: String {
        switch self {
        case .minimumWidth: "Smallest photo considered"
        case .personSize: "How large a person can be"
        case .crowdSize: "How many faces make a crowd"
        case .personConfidence: "How sure a person must be detected"
        case .peopleLabelConfidence: "How sure the scene must read as people"
        case .peopleLabelCorroborated: "How sure, when a body is also seen"
        case .bodyCorroboration: "How faint that body may be"
        case .natureConfidence: "How sure a scene must read as nature"
        case .outdoorCorroboration: "How sure a flower or plant must be outdoors"
        case .flawQuality: "How poor a photo may be"
        case .smudgeConfidence: "How sure a lens smudge must be"
        case .sameShotDistance: "How alike two photos must look"
        case .placeTownDistance: "Town or park"
        case .placeLandscapeDistance: "Landscape"
        case .placeRegionDistance: "Region"
        case .varietyTolerance: "How much rank the album gives up for variety"
        case .varietySimilarity: "How alike two photos must be to repeat each other"
        case .orderingWindow: "How many photos apart alike photos are kept"
        }
    }

    /// One sentence on what the line decides and which way each end leans.
    var summary: String {
        switch self {
        case .minimumWidth:
            "Photos narrower than this are not considered at all. Lower admits older, smaller photos; higher keeps only sharper ones."
        case .personSize:
            "A person taller than this share of the frame counts as the subject, and the photo is set aside. Higher lets bigger people through."
        case .crowdSize:
            "This many faces, however small, make a crowd and the photo is set aside. Higher tolerates busier scenes."
        case .personConfidence:
            "How certain the detector must be that a figure is a person before a large one sets the photo aside. Higher lets doubtful figures through."
        case .peopleLabelConfidence:
            "If the whole scene reads as “people” at least this strongly, the photo is set aside on its own. Higher sets aside fewer."
        case .peopleLabelCorroborated:
            "A weaker “people” reading, together with a large body in the frame, also sets a photo aside. Higher sets aside fewer."
        case .bodyCorroboration:
            "How faint a large body may be and still back up a weaker “people” reading. Higher asks for a clearer body."
        case .natureConfidence:
            "How strongly a scene must read as nature or a cityscape to be kept. Lower keeps more doubtful scenes; higher keeps only clear ones."
        case .outdoorCorroboration:
            "A flower or plant counts as nature only if the photo also reads as outdoors this strongly; otherwise it is a still life. Higher is stricter."
        case .flawQuality:
            "Photos rated below this on Apple’s quality scale — badly blurred, smeared, exposed — are set aside however good the scene. Lower sets aside fewer."
        case .smudgeConfidence:
            "How certain the detector must be of a finger or smudge on the lens to set a photo aside. Higher sets aside fewer."
        case .sameShotDistance:
            "Photos that look less different than this are collapsed into one shot, keeping the best. Lower collapses only near-identical retakes; higher folds in similar scenes."
        case .placeTownDistance:
            "A photo taken farther than this from the nearest known town or park is not counted as being at one. Higher names a town for photos taken further out."
        case .placeLandscapeDistance:
            "A photo taken farther than this from the nearest known landscape — a range of hills, a forest, a valley — is not counted as being in it. Higher stretches each landscape."
        case .placeRegionDistance:
            "A photo taken farther than this from a region’s own boundary is not counted as being in it. Higher stretches each region over coasts and borders."
        case .varietyTolerance:
            "How far below the best remaining photo the album may reach to pick something unlike what it already holds. 0 is strictly by rank; higher gives variety more room."
        case .varietySimilarity:
            "How alike two photos must be, in every way the app weighs, for the album to count the second as a repeat. Higher counts more photos as repeats."
        case .orderingWindow:
            "When the album is put in order, each photo is kept as different as possible from this many photos before it. Higher spreads alike photos further apart."
        }
    }

    /// The value in the user's own terms.
    func formatted(_ value: Double) -> String {
        switch self {
        case .minimumWidth:
            "\(Int(value).formatted()) px wide"
        case .personSize:
            "\(Int((value * 100).rounded()))% of the frame’s height"
        case .crowdSize:
            Int(value).counted("face")
        case .personConfidence, .peopleLabelConfidence, .peopleLabelCorroborated,
             .bodyCorroboration, .natureConfidence, .outdoorCorroboration, .smudgeConfidence:
            "\(Int((value * 100).rounded()))% sure"
        case .flawQuality:
            // Apple's score runs −1…1; said as how far up the scale it sits.
            "below \(Int(((value + 1) * 50).rounded()))% of the way up the scale"
        case .sameShotDistance, .varietySimilarity:
            value.formatted(.number.precision(.fractionLength(2))) + " apart"
        case .varietyTolerance:
            value.formatted(.number.precision(.fractionLength(2))) + " score points"
        case .placeTownDistance, .placeLandscapeDistance, .placeRegionDistance:
            "within about \(Int((value * Thresholds.kilometresPerDegree).rounded()).formatted()) km"
        case .orderingWindow:
            Int(value).counted("photo")
        }
    }
}

/// A set of labels the app decides something about photos by (FR-11.1): which
/// of Vision's scene and object labels read as people, as nature or a
/// cityscape, and as a flower or plant that needs outdoor corroboration.
///
/// The shipped membership is the `Thresholds` set. The user's changes are
/// stored as per-label overrides — "in" or "out" — rather than as a replaced
/// set, so a label Apple adds later takes the shipped answer and a user who
/// only removed one label has not frozen the rest.
nonisolated enum LabelSet: String, CaseIterable, Identifiable, Sendable {
    case people
    case natureScene
    case natureObject

    var id: String { rawValue }

    var shipped: Set<String> {
        switch self {
        case .people: Thresholds.peopleLabels
        case .natureScene: Thresholds.natureSceneLabels
        case .natureObject: Thresholds.natureObjectLabels
        }
    }

    var title: String {
        switch self {
        case .people: "What reads as people"
        case .natureScene: "What reads as nature or a cityscape"
        case .natureObject: "What reads as a flower or plant"
        }
    }

    var summary: String {
        switch self {
        case .people:
            "A scene Vision labels with any of these counts toward setting the photo aside as a photo of people."
        case .natureScene:
            "A scene Vision labels with any of these, confidently enough, is kept as nature or a cityscape."
        case .natureObject:
            "A flower or plant counts as nature only when the photo also reads as outdoors; otherwise it is a still life. These are the labels treated that way."
        }
    }

    var consequence: Standard.Consequence { .reexamine }

    /// A label as a person reads it: Vision's identifiers are snake_case
    /// vocabulary ("mountain_peak"), said here as words ("Mountain peak").
    /// Display only — the identifier stays what is stored and matched.
    nonisolated static func displayName(_ label: String) -> String {
        let words = label.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// Everything the user has adjusted, as a value anyone may read from anywhere.
///
/// Immutable and `Sendable` so the analysis pipeline, the ranker and the album
/// can each take one copy at the start of a job and use it throughout — a
/// standard that changed mid-job never gives one pass two answers.
nonisolated struct AdjustmentSnapshot: Sendable, Equatable {
    /// `Standard.rawValue` → the user's value. Absent means "as shipped".
    var values: [String: Double] = [:]
    /// `"<LabelSet.rawValue>:<label>"` → whether the label is in the set, for
    /// every label the user moved off its shipped membership.
    var labelOverrides: [String: Bool] = [:]
    /// Switch identifiers (see `Adjustments.switchKey`) the user turned off.
    var switchedOff: Set<String> = []

    func value(_ standard: Standard) -> Double {
        values[standard.rawValue].map(standard.clamped) ?? standard.shipped
    }

    func differsFromShipped(_ standard: Standard) -> Bool {
        value(standard) != standard.shipped
    }

    /// The set's membership as the user has left it.
    func labels(_ set: LabelSet) -> Set<String> {
        var members = set.shipped
        let prefix = set.rawValue + ":"
        for (key, isIn) in labelOverrides where key.hasPrefix(prefix) {
            let label = String(key.dropFirst(prefix.count))
            if isIn { members.insert(label) } else { members.remove(label) }
        }
        return members
    }

    func differsFromShipped(_ set: LabelSet) -> Bool { labels(set) != set.shipped }

    /// Whether any standard or label set is off its shipped value — what the
    /// "return every standard" command has to undo. Switches are not
    /// standards and are not counted.
    var standardsDifferAnywhere: Bool {
        Standard.allCases.contains { differsFromShipped($0) }
            || LabelSet.allCases.contains { differsFromShipped($0) }
    }

    func isOff(_ switchID: String) -> Bool { switchedOff.contains(switchID) }

    // Typed readers for the call sites, so each consumer says what it means.
    var minimumPixelWidth: Int { Int(value(.minimumWidth)) }
    var personProminenceHeight: CGFloat { CGFloat(value(.personSize)) }
    var crowdFaceCount: Int { Int(value(.crowdSize)) }
    var humanConfidenceThreshold: Float { Float(value(.personConfidence)) }
    var peopleLabelConfidenceThreshold: Float { Float(value(.peopleLabelConfidence)) }
    var corroboratedPeopleLabelThreshold: Float { Float(value(.peopleLabelCorroborated)) }
    var corroboratedHumanConfidenceThreshold: Float { Float(value(.bodyCorroboration)) }
    var natureConfidenceThreshold: Float { Float(value(.natureConfidence)) }
    var outdoorCorroborationThreshold: Float { Float(value(.outdoorCorroboration)) }
    var severelyFlawedAestheticsScore: Float { Float(value(.flawQuality)) }
    var lensSmudgeConfidenceThreshold: Float { Float(value(.smudgeConfidence)) }
    var nearDuplicateDistance: Float { Float(value(.sameShotDistance)) }
    var placeTownDistanceDegrees: Double { value(.placeTownDistance) }
    var placeLandscapeDistanceDegrees: Double { value(.placeLandscapeDistance) }
    var placeRegionDistanceDegrees: Double { value(.placeRegionDistance) }
    var albumMixScoreTolerance: Float { Float(value(.varietyTolerance)) }
    var albumMixQualitativeSimilarityDistance: Float { Float(value(.varietySimilarity)) }
    var albumDiversityWindow: Int { Int(value(.orderingWindow)) }
}

/// The user's adjustments (section 11): where they live, how they are read, and
/// how a change is carried out.
///
/// **Reading.** `current` is a lock-guarded in-memory snapshot, loaded from the
/// store when the container opens (`JudgmentStore.makeContainer`) and replaced
/// after every write or restore. It exists because the readers are everywhere
/// — the Vision pipeline off the main actor, the ranker's actor, the album's
/// store — and none of them should wait on a database to ask a number.
///
/// **Writing.** `apply` upserts one `AdjustmentRecord` per changed key (latest
/// write wins, see that type), rebuilds the snapshot, and posts `didChange` —
/// on the main thread, because its observers are views.
///
/// **Carrying a change out** (FR-11.1, "as FR-5.2 requires of any such
/// change"): the standards that change what the app *made of* a photo are
/// folded into the analysis version through `analysisGeneration`, exactly as an
/// OS-shipped Vision model change is (`VisionRevisionFingerprint`) — so the
/// existing machinery does the rest: records behind the version are re-examined
/// in the background, the app keeps serving the previous generation until the
/// new one is at least as complete (`AnalysisGeneration`), and no judgment is
/// touched. The place distances are folded into `placeFingerprint`, which
/// joins the gazetteer's own data fingerprint, so changing them re-resolves
/// every located photo's places the way new map data does. A standard that
/// only changes grouping or picking needs none of that and takes effect on the
/// next ranked read; one that changes which photos the library admits is
/// picked up by the scan the change triggers (`LibraryCatchUp`).
///
/// The generation is *derived from the effective values*, not bumped by the
/// call that changed them: `refreshAnalysisGeneration` compares a fingerprint
/// of the analysis standards against the one last acted on, and bumps when they
/// differ. That is what makes a change that arrives by restore (or, one day, by
/// iCloud) re-examine the library exactly like one made here, with no second
/// code path to forget.
nonisolated enum Adjustments {
    private static let log = Logger(subsystem: "space.remco.Firnlight", category: "Adjustments")

    /// Posted after the snapshot changed — always on the main thread, because
    /// every observer is a view or a main-actor model.
    static let didChange = Notification.Name("space.remco.Firnlight.adjustmentsDidChange")

    private static func announce() {
        Task { @MainActor in NotificationCenter.default.post(name: didChange, object: nil) }
    }

    private static let state = OSAllocatedUnfairLock(initialState: AdjustmentSnapshot())

    static var current: AdjustmentSnapshot { state.withLock { $0 } }

    // MARK: Keys

    private static let standardPrefix = "standard."
    private static let switchPrefix = "off."
    private static let labelPrefix = "label."

    static func standardKey(_ standard: Standard) -> String { standardPrefix + standard.rawValue }

    /// `switchID` is `TraitGroup.switchID` or `PlaceScale.switchID(for:)`.
    static func switchKey(_ switchID: String) -> String { switchPrefix + switchID }

    static func labelKey(_ set: LabelSet, _ label: String) -> String { "\(labelPrefix)\(set.rawValue):\(label)" }

    // MARK: Loading

    /// Rebuilds the snapshot from the store. Called when the container opens
    /// and after anything that wrote records behind `apply`'s back (a restore).
    ///
    /// **Throws.** A failed read is not "no adjustments": taking it for one
    /// would run the analysis, the ranker, the album and the scan on the
    /// shipped lines after the user moved them, with nothing on screen saying
    /// so — and a scan on those lines can delete records the user's lines keep.
    /// At launch the error stops the app opening (`JudgmentStore.makeContainer`,
    /// which the app already answers with `StoreUnavailableView`: it says what
    /// happened and that nothing was changed); after a restore it is the
    /// restore's own reported failure.
    static func load(from context: ModelContext) throws {
        let records = try context.fetch(FetchDescriptor<AdjustmentRecord>())
        let snapshot = snapshot(from: records)
        let changed = state.withLock { held -> Bool in
            defer { held = snapshot }
            return held != snapshot
        }
        try loadAnalysisState(from: context)
        try refreshAnalysisGeneration(for: snapshot, in: context)
        if changed { announce() }
    }

    private static func snapshot(from records: [AdjustmentRecord]) -> AdjustmentSnapshot {
        // Latest write per key, cleared ones counting as "as shipped".
        var latest: [String: AdjustmentRecord] = [:]
        for record in records {
            if let held = latest[record.key], held.timestamp >= record.timestamp { continue }
            latest[record.key] = record
        }
        var snapshot = AdjustmentSnapshot()
        for (key, record) in latest where !record.isCleared {
            if key.hasPrefix(standardPrefix) {
                snapshot.values[String(key.dropFirst(standardPrefix.count))] = record.value
            } else if key.hasPrefix(switchPrefix) {
                snapshot.switchedOff.insert(String(key.dropFirst(switchPrefix.count)))
            } else if key.hasPrefix(labelPrefix) {
                snapshot.labelOverrides[String(key.dropFirst(labelPrefix.count))] = record.value != 0
            }
        }
        return snapshot
    }

    // MARK: Writing

    /// One change: set `key` to `value`, or — `nil` — back to the shipped state.
    struct Edit: Sendable {
        var key: String
        var value: Double?
    }

    /// Writes the edits that actually change something, as one save.
    @concurrent
    static func apply(_ edits: [Edit], container: ModelContainer) async throws {
        let context = ModelContext(container)
        let records = try context.fetch(FetchDescriptor<AdjustmentRecord>())
        let before = snapshot(from: records)
        let now = Date()
        for edit in edits {
            let matching = records.filter { $0.key == edit.key }
            let newest = matching.max { $0.timestamp < $1.timestamp }
            let currentlyAdjusted = newest.map { !$0.isCleared } ?? false
            // Already as asked: write nothing, so redoing a change moves nothing.
            if let value = edit.value {
                if currentlyAdjusted, newest?.value == value { continue }
            } else if !currentlyAdjusted {
                continue
            }
            // One row per key: stale duplicates (from merged restores) go.
            for stale in matching where stale !== newest { context.delete(stale) }
            if let newest {
                newest.value = edit.value ?? 0
                newest.isCleared = edit.value == nil
                newest.timestamp = now
            } else if let value = edit.value {
                context.insert(AdjustmentRecord(key: edit.key, value: value, isCleared: false, timestamp: now))
            }
        }
        try context.save()
        let after = snapshot(from: try context.fetch(FetchDescriptor<AdjustmentRecord>()))
        guard after != before else { return }
        // Generation first: new standards must never be live under the old
        // analysis version, or photos would be stamped current under lines
        // they were not examined by (FR-5.2). If this throws, the stored rows
        // take effect — with their generation — at the next load instead.
        try refreshAnalysisGeneration(for: after, in: context)
        state.withLock { $0 = after }
        log.info("Adjustments changed: \(after.values.count) standards moved, \(after.labelOverrides.count) labels moved, \(after.switchedOff.count) switched off")
        announce()
    }

    /// FR-11.1's one command: every standard and every label set back to its
    /// shipped value. The switches of FR-11.2 are not standards and stay as
    /// the user set them — the command's name states its act (FR-8.13).
    @concurrent
    static func returnAllToShipped(container: ModelContainer) async throws {
        let snapshot = current
        let edits = snapshot.values.keys.map { Edit(key: standardPrefix + $0, value: nil) }
            + snapshot.labelOverrides.keys.map { Edit(key: labelPrefix + $0, value: nil) }
        try await apply(edits, container: container)
    }

    // MARK: Analysis generation

    /// Where an earlier build of this branch kept the generation and the
    /// fingerprint, read once to seed the store row (`loadAnalysisState`).
    private static let legacyGenerationKey = "space.remco.Firnlight.adjustments.analysisGeneration"
    private static let legacyFingerprintKey = "space.remco.Firnlight.adjustments.analysisFingerprint"

    private struct AnalysisState {
        var generation = 0
        var fingerprint: String?
    }
    private static let analysisState = OSAllocatedUnfairLock(initialState: AnalysisState())

    /// How many times the user's analysis standards have changed on this
    /// device — folded into `Thresholds.currentAnalysisVersion`. 0 until they
    /// first change, so an app whose user has never adjusted anything has the
    /// same version it had before this existed (FR-5.2: a change that doesn't
    /// alter how photos are examined re-examines nothing). Read from memory;
    /// the truth is `AnalysisStateRecord`, in the same store as the records the
    /// version describes.
    static var analysisGeneration: Int { analysisState.withLock { $0.generation } }

    /// Reads the generation from the local store into memory, seeding the row
    /// (from preferences, if an earlier build left it there) when there is none.
    private static func loadAnalysisState(from context: ModelContext) throws {
        if let row = try context.fetch(FetchDescriptor<AnalysisStateRecord>()).first {
            let stored = AnalysisState(generation: row.generation, fingerprint: row.fingerprint)
            analysisState.withLock { $0 = stored }
            return
        }
        let defaults = AppDefaults.store
        let seeded = AnalysisState(
            generation: defaults.integer(forKey: legacyGenerationKey),
            fingerprint: defaults.string(forKey: legacyFingerprintKey)
        )
        context.insert(AnalysisStateRecord(generation: seeded.generation, fingerprint: seeded.fingerprint))
        try context.save()
        analysisState.withLock { $0 = seeded }
    }

    /// The effective values of the standards and label sets that change what
    /// the app makes of a photo. Not the stored rows: a value moved and moved
    /// back is the same examination, and a standard set to its own shipped
    /// value is no change.
    private static func analysisFingerprint(_ snapshot: AdjustmentSnapshot) -> String {
        let numbers = Standard.allCases
            .filter { $0.consequence == .reexamine }
            .map { "\($0.rawValue)=\(snapshot.value($0))" }
        let labels = LabelSet.allCases
            .filter { snapshot.differsFromShipped($0) }
            .map { "\($0.rawValue)=" + snapshot.labels($0).sorted().joined(separator: ",") }
        return (numbers + labels).joined(separator: "|")
    }

    /// The effective place distances: what `LibraryScanner` compares against
    /// the distances the records were last resolved with, so a change
    /// re-resolves every located photo's places.
    static var placeFingerprint: String { placeFingerprint(of: current) }

    /// What it is with every distance as shipped.
    static var shippedPlaceFingerprint: String { placeFingerprint(of: AdjustmentSnapshot()) }

    private static func placeFingerprint(of snapshot: AdjustmentSnapshot) -> String {
        Standard.allCases
            .filter { $0.consequence == .reresolve }
            .map { "\($0.rawValue)=\(snapshot.value($0))" }
            .joined(separator: "|")
    }

    private static func refreshAnalysisGeneration(for snapshot: AdjustmentSnapshot, in context: ModelContext) throws {
        let now = analysisFingerprint(snapshot)
        let held = analysisState.withLock { $0 }
        // No record of what was last acted on means the shipped values were.
        let last = held.fingerprint ?? analysisFingerprint(AdjustmentSnapshot())
        guard now != last else { return }
        let next = AnalysisState(generation: held.generation + 1, fingerprint: now)
        // Written to the store first: memory moves only once the truth has.
        if let row = try context.fetch(FetchDescriptor<AnalysisStateRecord>()).first {
            row.generation = next.generation
            row.fingerprint = next.fingerprint
        } else {
            context.insert(AnalysisStateRecord(generation: next.generation, fingerprint: next.fingerprint))
        }
        try context.save()
        analysisState.withLock { $0 = next }
        log.info("Analysis standards changed; the library will be re-examined")
    }

    // MARK: Carrying between devices (FR-7.4, FR-9.1)

    /// One adjustment as it travels in a judgments archive.
    struct Archived: Codable, Sendable {
        var key: String
        var value: Double
        var isCleared: Bool
        var timestamp: Date
    }

    static func archived(in context: ModelContext) throws -> [Archived] {
        try context.fetch(FetchDescriptor<AdjustmentRecord>()).map {
            Archived(key: $0.key, value: $0.value, isCleared: $0.isCleared, timestamp: $0.timestamp)
        }
    }

    /// Merges archived adjustments into `context` by the rule they merge across
    /// devices: per key, the later write wins. Returns how many keys the
    /// archive changed here. The caller saves the context and then calls
    /// `load(from:)`.
    static func merge(_ incoming: [Archived], into context: ModelContext) throws -> Int {
        var newest: [String: AdjustmentRecord] = [:]
        for record in try context.fetch(FetchDescriptor<AdjustmentRecord>()) {
            if let held = newest[record.key], held.timestamp >= record.timestamp { continue }
            newest[record.key] = record
        }
        var changed = 0
        for item in incoming {
            // A key this build does not know is kept verbatim, so a newer
            // build's adjustment is not lost passing through an older one.
            if let held = newest[item.key] {
                guard item.timestamp > held.timestamp else { continue }
                let differs = held.isCleared != item.isCleared || (!item.isCleared && held.value != item.value)
                held.value = item.value
                held.isCleared = item.isCleared
                held.timestamp = item.timestamp
                if differs { changed += 1 }
            } else {
                let record = AdjustmentRecord(key: item.key, value: item.value, isCleared: item.isCleared, timestamp: item.timestamp)
                context.insert(record)
                newest[item.key] = record
                if !item.isCleared { changed += 1 }
            }
        }
        return changed
    }
}
