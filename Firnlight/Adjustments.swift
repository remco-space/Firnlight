import CoreGraphics
import Foundation
import SwiftData
import os

/// A line the app draws about photos, in the user's own terms (FR-11.1).
///
/// The *shipped* value of every case is the constant `Thresholds` holds, with
/// its rationale and tuning history; nothing here restates a number. What this
/// type adds is what the settings need to show it honestly: how to say the
/// value in words, how far it may sensibly be moved, and what moving it sets in
/// motion (`Consequence`) — FR-8.13's "before the act".
///
/// The set is deliberately the lines that decide something *about a photo*:
/// what is considered (FR-2.1), what is set aside (FR-3.1), what counts as the
/// same shot (FR-4.2), how readily the album trades rank for variety (FR-6.1).
/// What governs how the app works rather than what it decides about photos —
/// pace, battery and network care, the interface, how it learns, the desktop
/// shape — is not here, by FR-11.1's own exclusion. A new line the app draws
/// is a new case: adding one here is what makes it appear in Settings, which is
/// the only place FR-11.1 allows it to live.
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
    // How the album trades rank for variety (FR-6.1)
    case varietyTolerance
    case varietySimilarity

    var id: String { rawValue }

    /// What moving a standard sets in motion, ordered by how much work it is.
    /// The settings name the heaviest consequence among a pending change's
    /// standards before it is applied (FR-11.1, FR-8.13).
    enum Consequence: Int, Comparable, Sendable {
        /// Only how photos are ordered, grouped or picked: live, at once, in
        /// the grid and duels; the album at the next sync (FR-6.10).
        case reorder
        /// Which photos the library admits: the library is looked over again
        /// and photos that now qualify are examined.
        case refind
        /// What the app made of each photo changes: the whole library is
        /// re-examined in the background (FR-5.2).
        case reexamine

        static func < (lhs: Consequence, rhs: Consequence) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    enum Section: Int, CaseIterable, Identifiable, Sendable {
        case considered, setAside, sameShot, variety
        var id: Int { rawValue }

        var title: String {
            switch self {
            case .considered: "What counts as a candidate"
            case .setAside: "What is set aside"
            case .sameShot: "What counts as the same shot"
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
        case .varietyTolerance, .varietySimilarity: .variety
        }
    }

    var consequence: Consequence {
        switch self {
        case .minimumWidth: .refind
        case .sameShotDistance, .varietyTolerance, .varietySimilarity: .reorder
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
        case .varietyTolerance: Double(Thresholds.albumMixScoreTolerance)
        case .varietySimilarity: Double(Thresholds.albumMixQualitativeSimilarityDistance)
        }
    }

    /// How far the control may be moved. Wide enough to disagree with the
    /// shipped line in either direction, narrow enough that no setting can
    /// switch its own rule off by accident (a bar of 0 or 100% is not a line).
    var range: ClosedRange<Double> {
        switch self {
        case .minimumWidth: 1000...8000
        case .personSize: 0.02...0.6
        case .crowdSize: 2...20
        case .personConfidence: 0.05...0.95
        case .peopleLabelConfidence: 0.3...0.99
        case .peopleLabelCorroborated: 0.1...0.9
        case .bodyCorroboration: 0.02...0.6
        case .natureConfidence: 0.1...0.9
        case .outdoorCorroboration: 0.05...0.9
        case .flawQuality: (-1)...0
        case .smudgeConfidence: 0.3...0.99
        case .sameShotDistance: 0.1...1.5
        case .varietyTolerance: 0...1
        case .varietySimilarity: 0.01...0.5
        }
    }

    var step: Double {
        switch self {
        case .minimumWidth: 100
        case .crowdSize: 1
        default: 0.01
        }
    }

    /// Snapped to the step so a value restored from another build, or one
    /// dragged between marks, is always one the control can show.
    func clamped(_ value: Double) -> Double {
        let snapped = (value / step).rounded() * step
        return min(max(snapped, range.lowerBound), range.upperBound)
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
        case .varietyTolerance: "How much rank the album gives up for variety"
        case .varietySimilarity: "How alike two photos must be to repeat each other"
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
        case .varietyTolerance:
            "How far below the best remaining photo the album may reach to pick something unlike what it already holds. 0 is strictly by rank; higher gives variety more room."
        case .varietySimilarity:
            "How alike two photos must be, in every way the app weighs, for the album to count the second as a repeat. Higher counts more photos as repeats."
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
            "\(Int(value)) faces"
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
        }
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
    /// Switch identifiers (see `Adjustments.switchKey`) the user turned off.
    var switchedOff: Set<String> = []

    func value(_ standard: Standard) -> Double {
        values[standard.rawValue].map(standard.clamped) ?? standard.shipped
    }

    func differsFromShipped(_ standard: Standard) -> Bool {
        value(standard) != standard.shipped
    }

    var differsAnywhere: Bool {
        !switchedOff.isEmpty || Standard.allCases.contains(where: differsFromShipped)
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
    var albumMixScoreTolerance: Float { Float(value(.varietyTolerance)) }
    var albumMixQualitativeSimilarityDistance: Float { Float(value(.varietySimilarity)) }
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
/// write wins, see that type), rebuilds the snapshot, and posts `didChange`.
///
/// **Carrying a change out** (FR-11.1, "as FR-5.2 requires of any such
/// change"): the standards that change what the app *made of* a photo are
/// folded into the analysis version through `analysisGeneration`, exactly as an
/// OS-shipped Vision model change is (`VisionRevisionFingerprint`) — so the
/// existing machinery does the rest: records behind the version are re-examined
/// in the background, the app keeps serving the previous generation until the
/// new one is at least as complete (`AnalysisGeneration`), and no judgment is
/// touched. A standard that only changes grouping or picking needs none of that
/// and takes effect on the next ranked read; one that changes which photos the
/// library admits is picked up by the scan the change triggers
/// (`LibraryCatchUp`).
///
/// The generation is *derived from the effective values*, not bumped by the
/// call that changed them: `refreshAnalysisGeneration` compares a fingerprint
/// of the analysis standards against the one last acted on, and bumps when they
/// differ. That is what makes a change that arrives by restore (or, one day, by
/// iCloud) re-examine the library exactly like one made here, with no second
/// code path to forget.
nonisolated enum Adjustments {
    private static let log = Logger(subsystem: "space.remco.Firnlight", category: "Adjustments")

    /// Posted (from any thread) after the snapshot changed.
    static let didChange = Notification.Name("space.remco.Firnlight.adjustmentsDidChange")

    private static let state = OSAllocatedUnfairLock(initialState: AdjustmentSnapshot())

    static var current: AdjustmentSnapshot { state.withLock { $0 } }

    // MARK: Keys

    private static let standardPrefix = "standard."
    private static let switchPrefix = "off."

    static func standardKey(_ standard: Standard) -> String { standardPrefix + standard.rawValue }

    /// `switchID` is `TraitSwitch.id` — `trait:<group>` or `place:<scale>:<name>`.
    static func switchKey(_ switchID: String) -> String { switchPrefix + switchID }

    // MARK: Loading

    /// Rebuilds the snapshot from the store. Called when the container opens
    /// and after anything that wrote records behind `apply`'s back (a restore).
    static func load(from context: ModelContext) {
        let records = (try? context.fetch(FetchDescriptor<AdjustmentRecord>())) ?? []
        let snapshot = snapshot(from: records)
        let changed = state.withLock { held -> Bool in
            defer { held = snapshot }
            return held != snapshot
        }
        refreshAnalysisGeneration(for: snapshot)
        if changed { NotificationCenter.default.post(name: didChange, object: nil) }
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
        state.withLock { $0 = after }
        refreshAnalysisGeneration(for: after)
        log.info("Adjustments changed: \(after.values.count) standards moved, \(after.switchedOff.count) switched off")
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    /// FR-11.1's one command: every standard, and every switch, back to shipped.
    @concurrent
    static func returnAllToShipped(container: ModelContainer) async throws {
        let snapshot = current
        let edits = snapshot.values.keys.map { Edit(key: standardPrefix + $0, value: nil) }
            + snapshot.switchedOff.map { Edit(key: switchKey($0), value: nil) }
        try await apply(edits, container: container)
    }

    // MARK: Analysis generation

    private static let generationKey = "space.remco.Firnlight.adjustments.analysisGeneration"
    private static let fingerprintKey = "space.remco.Firnlight.adjustments.analysisFingerprint"
    private static let generationLock = OSAllocatedUnfairLock()

    /// How many times the user's analysis standards have changed on this
    /// device — folded into `Thresholds.currentAnalysisVersion`. 0 until they
    /// first change, so an app whose user has never adjusted anything has the
    /// same version it had before this existed (FR-5.2: a change that doesn't
    /// alter how photos are examined re-examines nothing).
    static var analysisGeneration: Int { UserDefaults.standard.integer(forKey: generationKey) }

    /// The effective values of the standards that change what the app makes of
    /// a photo. Not the stored rows: a value moved and moved back is the same
    /// examination, and a standard set to its own shipped value is no change.
    private static func analysisFingerprint(_ snapshot: AdjustmentSnapshot) -> String {
        Standard.allCases
            .filter { $0.consequence == .reexamine }
            .map { "\($0.rawValue)=\(snapshot.value($0))" }
            .joined(separator: "|")
    }

    private static func refreshAnalysisGeneration(for snapshot: AdjustmentSnapshot) {
        generationLock.withLock {
            let defaults = UserDefaults.standard
            let now = analysisFingerprint(snapshot)
            // No record of what was last acted on means the shipped values were.
            let last = defaults.string(forKey: fingerprintKey)
                ?? analysisFingerprint(AdjustmentSnapshot())
            guard now != last else { return }
            defaults.set(defaults.integer(forKey: generationKey) + 1, forKey: generationKey)
            defaults.set(now, forKey: fingerprintKey)
            log.info("Analysis standards changed; the library will be re-examined")
        }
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
