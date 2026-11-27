import Accelerate
import Foundation
import SwiftData
import os

/// A ranked, deduplicated wallpaper candidate ready for display.
nonisolated struct Candidate: Sendable, Identifiable, Equatable {
    let localIdentifier: String
    let aestheticsScore: Float
    let isFavorite: Bool
    /// Raw (pre-sigmoid) preference score; nil until the ranker has scored it.
    let preferenceScore: Float?
    /// FR-4.8's "Ignore This Photo" state — `PhotoRecord.isExcluded` — carried
    /// on the candidate itself, rather than looked up per cell, so the grid's
    /// thumbnail overlay can render the toggle's current state without a
    /// per-cell fetch on the main actor (FR-8.2). Defaulted so every existing
    /// memberwise-init call site (duel cards, in particular, which don't
    /// carry either verdict flag) keeps compiling.
    // `var`, not `let`: a `let` stored property with an inline default is
    // excluded from the synthesized memberwise initializer entirely (it
    // becomes fixed at that value, unassignable via `init`), which is the
    // opposite of what's needed here — every existing call site should keep
    // compiling with these defaulting to `false`, while the handful that do
    // know the photo's verdict/ignore state still need to pass it in.
    var isIgnored: Bool = false
    /// FR-4.6's "Not Wallpaper Material" toggle's current state: whether the
    /// photo's *latest* verdict (FR-4.9 — however given, grid action or a
    /// duel's "Both Are Bad") is bad. Same rationale as `isIgnored`: rides on
    /// `Candidate` so the overlay renders live without a per-cell fetch.
    var isNotWallpaperMaterial: Bool = false

    var id: String { localIdentifier }

    /// 0–1 number for the UI: sigmoid of the raw preference score once the
    /// ranker has run, else the aesthetics prior.
    var displayScore: Float {
        preferenceScore.map(Candidate.sigmoid) ?? aestheticsScore
    }

    /// Logistic squash shared by the ranker and the display layer.
    static func sigmoid(_ z: Float) -> Float {
        1 / (1 + exp(-max(-30, min(30, z))))
    }
}

extension Data {
    /// Reinterprets raw bytes as a feature-print vector.
    nonisolated var floatVector: [Float] {
        withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}

/// SwiftData queries for the ranking pipeline.
///
/// A plain actor owning its own `ModelContext` — deliberately NOT
/// `@ModelActor`. `@ModelActor`'s `DefaultSerialModelExecutor` runs each job
/// on the thread of whichever caller awaited it (verified empirically on
/// macOS 27 with a probe): called from main-actor code, as every view model
/// in this app does, every fetch/rank/dedupe silently became main-thread
/// work — the FR-8.2 beachball on switching to the Export tab was
/// `suggestedAlbumSize()`'s O(n²) dedupe walk sampled ON the main thread
/// despite living in a "background" model actor. A plain actor's default
/// executor lives on the cooperative pool, so cross-actor calls genuinely
/// hop off main. The context is created lazily on first actor-isolated
/// access — never in the init, which is nonisolated and so runs on the
/// caller's (main) thread: a `ModelContext` binds to the queue that creates
/// it, and a main-created context used from the pool draws Core Data's
/// "Unbinding from the main queue" recovery path on every use. Created
/// lazily by the actor's own executor and only ever touched from
/// actor-isolated methods, it is both correctly bound and serialized.
/// `PreferenceRanker` and `AnalysisQueue` follow the same pattern for the
/// same reasons.
actor FeatureStore {
    private let modelContainer: ModelContainer
    private lazy var modelContext = ModelContext(modelContainer)

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    struct RankedResult: Sendable, Equatable {
        let candidates: [Candidate]
        let acceptedCount: Int
        let suppressedCount: Int
    }

    /// Top candidates in rank order, with greedy near-duplicate suppression:
    /// walking the ranked list best-first, a candidate is dropped when its
    /// feature-print distance to any already-kept candidate is below
    /// `Thresholds.nearDuplicateDistance`. The walk's order *is* the ranking,
    /// so the first member of a cluster it reaches is already that cluster's
    /// best by the standard everything else here ranks by, and nothing later
    /// ever takes the slot from it — FR-4.3, "the app keeps the best of the
    /// bunch by the same standards it ranks by".
    func rankedCandidates(limit: Int = Thresholds.gridMaxCandidates) throws -> RankedResult {
        let core = try rankedCore(limit: limit)
        return RankedResult(
            candidates: core.kept,
            acceptedCount: core.accepted,
            suppressedCount: core.suppressed
        )
    }

    /// Album membership AND playback order (FR-6.1, FR-6.2).
    ///
    /// Membership is not simply the top `limit` by rank: `selectDiverseMix`
    /// walks the *whole* deduplicated, ranked pool (`rankedCore(limit:
    /// .max)` — the same uncapped-pool precedent `suggestedAlbumSize`'s own
    /// zone walk already set for FR-6.4, "no working shortcut quietly
    /// narrows the pool") and may prefer a lower-but-nearly-as-good, more
    /// varied photo over a higher one that repeats what's already chosen —
    /// see that function's doc comment for exactly how "nearly alike" is
    /// bounded so a clearly-better photo never loses its place. Once
    /// membership is settled, the sequence is separately reordered to
    /// greedily maximize the minimum feature-print distance to recently
    /// placed photos (FR-6.2), so consecutive wallpapers also look as
    /// different as possible — a distinct concern from *which* photos are
    /// in the album at all.
    func albumCandidates(limit: Int) throws -> RankedResult {
        let core = try rankedCore(limit: .max)
        let mix = selectDiverseMix(
            candidates: core.kept,
            vectors: core.vectors,
            signatures: core.signatures,
            limit: limit
        )
        return RankedResult(
            candidates: diversityOrdered(mix.candidates, vectors: mix.vectors),
            acceptedCount: core.accepted,
            suppressedCount: core.suppressed
        )
    }

    /// Ignored photos (isExcluded), newest first — for the Library tab's
    /// Ignored view (FR-4.9), where the same toggle un-ignores them.
    func ignoredCandidates() throws -> [Candidate] {
        let descriptor = FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.isExcluded },
            sortBy: [SortDescriptor(\.creationDate, order: .reverse)]
        )
        let badVerdictKeys = try latestBadVerdictKeys()
        return try modelContext.fetch(descriptor).map { candidate(for: $0, badVerdictKeys: badVerdictKeys) }
    }

    /// Photos whose *latest* verdict is bad (FR-4.9), however given — a grid
    /// "Not Wallpaper Material" or a duel's "Both Are Bad" write the same
    /// `VerdictRecord` shape — newest first, for the Library tab's own view.
    ///
    /// Ignored photos are excluded (`isNature && !isExcluded`, same as the
    /// ranked queries) even if they also carry a bad verdict: an ignored
    /// photo is fully out of the pipeline and the Ignored view already owns
    /// showing it; listing it here too would surface it somewhere its
    /// ignored state isn't visible. Un-ignoring it brings it back to this
    /// list on the next fetch if the bad verdict is still its latest one.
    func notWallpaperMaterialCandidates() throws -> [Candidate] {
        let badVerdictKeys = try latestBadVerdictKeys()
        guard !badVerdictKeys.isEmpty else { return [] }
        let descriptor = FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.isNature && !$0.isExcluded },
            sortBy: [SortDescriptor(\.creationDate, order: .reverse)]
        )
        return try modelContext.fetch(descriptor)
            .filter { badVerdictKeys.contains($0.judgmentKey) }
            .map { candidate(for: $0, badVerdictKeys: badVerdictKeys) }
    }

    /// `PhotoRecord.judgmentKey`s whose latest verdict (FR-4.9) is bad.
    /// Fetched and reduced ONCE per public query — never per record — and
    /// threaded into `candidate(for:badVerdictKeys:)`, the same once-per-query
    /// discipline `rankedCore` already applies to its own vector-distance
    /// walk: a per-cell fetch would run on the calling actor for every row
    /// in the grid, which is exactly the kind of per-row store traffic
    /// FR-8.2 exists to avoid.
    private func latestBadVerdictKeys() throws -> Set<String> {
        let verdicts = try modelContext.fetch(
            FetchDescriptor<VerdictRecord>(sortBy: [SortDescriptor(\.timestamp)])
        )
        let latest = VerdictCalibration.latestByPhoto(verdicts)
        return Set(latest.compactMap { key, isGood in isGood ? nil : key })
    }

    /// FR-6.1's diversity signature for one candidate: all five of
    /// FR-5.14's place scales `selectDiverseMix` counts repetition over
    /// (not only fine and landscape — a region and a country are each one of
    /// the places FR-5.14 itself names, so leaving either uncounted let an
    /// album fill from one region or country as long as the towns inside it
    /// differed; likewise the network scale, where the network allows —
    /// "one more of the places the photo is known by" counts for variety
    /// exactly as the offline ones do), which quarter of the calendar year
    /// it was taken in, and a combined "everything else" vector — the
    /// feature print plus every `ScalarTrait` — for `repetitionCount`'s
    /// qualitative-similarity check. Nil fields are FR-3.8 gaps (no
    /// location, no date, no network resolution yet) and simply never
    /// repeat anything — a candidate missing a signal can't be judged
    /// similar-by-that-signal to anything.
    private struct MixSignature: Sendable {
        let placeFine: String?
        let placeLandscape: String?
        let placeRegion: String?
        let placeCoarse: String?
        let placeNetwork: String?
        let seasonQuarter: Int?
        let featureVector: [Float]
        let scalarVector: [Float]
    }

    private func rankedCore(limit: Int) throws -> (kept: [Candidate], vectors: [[Float]], signatures: [MixSignature], accepted: Int, suppressed: Int) {
        // Diagnostic timing (FR-8.2) — read live via `log stream`, not
        // persisted. `rankedCore(limit: .max)` (`albumCandidates`) is the
        // walk measured live at 160–196% CPU sustained for 20+ minutes
        // against a real 16k-photo library, re-run on every `RankingClock`
        // bump including ones (a resolved place name) this walk's own
        // near-duplicate logic never reads at all — see `Thresholds
        // .placeNameLookupBatchSize`'s tuning note.
        let start = ContinuousClock.now
        let limitDescription = limit == .max ? "max" : String(limit)
        // Same serving-generation restriction as
        // `PreferenceRanker.loadEntries()`, and for the same reason (FR-5.2):
        // this walk ranks candidates against one another by score, so a photo
        // carrying a different Vision pipeline's feature print and aesthetics
        // score can't be compared "on equal terms" against one examined the
        // serving generation's way. It rejoins the grid/album once
        // `AnalysisQueue` re-examines it in the background and the new
        // generation takes over — see `AnalysisGeneration`.
        let version = AnalysisGeneration.servingVersion(in: modelContext)
        let descriptor = FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.isNature && !$0.isExcluded && $0.analysisVersion == version }
        )
        let fetched = try modelContext.fetch(descriptor)
        let badVerdictKeys = try latestBadVerdictKeys()

        // Two tiers: records the ranker has scored rank by their raw score;
        // unscored ones (new scans, edited photos awaiting rescore) sit BELOW
        // all of them, ordered by aesthetics plus the favorite prior. Raw
        // scores are unbounded and the prior is 0–1, so the two scales must
        // never interleave. Unscored records are short-lived: analysis
        // completion triggers a ranker rescore (AnalysisModel).
        let unscored = PreferenceRanker.unscoredOrder()
        func rankKey(_ record: PhotoRecord) -> (Int, Float) {
            if let score = record.preferenceScore {
                (1, score)
            } else {
                (0, unscored.key(aesthetics: record.aestheticsScore, isFavorite: record.isFavorite))
            }
        }
        // Ties — every unscored photo when the user has switched Apple's rating
        // off and no favorite weight is learned yet, say — end on the photo's
        // device-independent key, so the same library, judgments and
        // adjustments always give the same order (FR-5.2), not whichever order
        // the store happened to return.
        let records = fetched.sorted {
            let lhs = rankKey($0), rhs = rankKey($1)
            if lhs != rhs { return lhs > rhs }
            return $0.judgmentKey != $1.judgmentKey ? $0.judgmentKey < $1.judgmentKey : $0.localIdentifier < $1.localIdentifier
        }

        let sameShotDistance = Adjustments.current.nearDuplicateDistance // FR-11.1
        let thresholdSquared = sameShotDistance * sameShotDistance
        var kept: [Candidate] = []
        var keptVectors: [[Float]] = []
        var keptSignatures: [MixSignature] = []
        var suppressed = 0

        // The walk stops at the cutoff. Nothing below it can change the
        // result any more: it can neither be kept (the grid is full) nor take
        // a cluster slot from something ranked above it, since FR-4.3 hands
        // every cluster to its best-ranked member and the walk has already
        // passed it. `suppressed` therefore counts the duplicates found down
        // to the cutoff, which is also what keeps the walk off
        // O(library × limit × dims) on every load.
        for (index, record) in records.enumerated() {
            if kept.count >= limit { break }
            // A newer `RankingClock` bump may already have superseded this
            // call (SwiftUI's `.task(id:)` cancels the old one), most often
            // from something (a resolved place name) this exact walk never
            // reads — see `Thresholds.placeNameLookupBatchSize`'s tuning
            // note. Checked periodically, not every record: the check
            // itself is real work too, and this loop already runs up to
            // library size on the `.max`-limit call `albumCandidates` makes.
            // Bailing out here is a pure win either way — a cancelled call's
            // result was always going to be discarded, so cutting the walk
            // short changes nothing about what a call that finishes ever
            // returns.
            if index % 2000 == 0 { try Task.checkCancellation() }
            guard let data = record.featurePrint else { continue }
            let vector = data.floatVector

            let clusterIndex = keptVectors.firstIndex {
                $0.count == vector.count && vDSP.distanceSquared($0, vector) < thresholdSquared
            }
            if clusterIndex != nil {
                // The cluster already holds its best member: `records` is
                // sorted best-first by `rankKey`, the same standard the whole
                // app ranks by, so whatever was kept first outranks this.
                // Nothing is swapped in over it on a standard ranking itself
                // doesn't use — an earlier revision handed the slot to a
                // Photos favorite, or to the more level of the two, either of
                // which could demote a higher-ranked photo on grounds the
                // user's own choices never asked for (FR-4.3, and FR-5.2's
                // "no trait counts for more or less than the user's own
                // decisions imply" — favoriteness and levelness both already
                // reach the ranking through learned weights).
                suppressed += 1
            } else {
                kept.append(candidate(for: record, badVerdictKeys: badVerdictKeys))
                keptVectors.append(vector)
                keptSignatures.append(Self.mixSignature(of: record, vector: vector))
            }
        }

        Self.log.info("rankedCore(limit: \(limitDescription, privacy: .public)): \(records.count) records, \(kept.count) kept, \(suppressed) suppressed, in \(ContinuousClock.now - start, privacy: .public)")
        return (kept, keptVectors, keptSignatures, records.count, suppressed)
    }

    /// FR-6.1's diversity signature for one record — see `MixSignature`.
    /// Resolved through the exact same shared function `PreferenceRanker`
    /// uses (`PlaceHierarchy.resolvedNames`), so "the same place" means the
    /// same thing to the mix selection here as it does to the ranking
    /// itself — the two computing this independently is exactly what once
    /// let them disagree.
    private static func mixSignature(of record: PhotoRecord, vector: [Float]) -> MixSignature {
        let names = PlaceHierarchy.resolvedNames(for: record)
        // Same quarter-of-the-year granularity as the ranker's own
        // `PreferenceRanker.seasonFraction`, coarsened from a continuous
        // fraction to four buckets — FR-6.1 asks whether the album repeats a
        // *season*, not whether two photos share a calendar day.
        let seasonQuarter = record.creationDate.map {
            min(3, Int(PreferenceRanker.seasonFraction(of: $0) * 4))
        }
        return MixSignature(
            placeFine: names.fine,
            placeLandscape: names.landscape,
            placeRegion: names.region,
            placeCoarse: names.coarse,
            placeNetwork: names.network,
            seasonQuarter: seasonQuarter,
            featureVector: vector,
            scalarVector: PreferenceRanker.traits(of: record).values
        )
    }

    /// FR-6.1: picks exactly `limit` candidates from `candidates` (already
    /// ranked best-first and deduplicated by `rankedCore`) favoring variety
    /// among near-ties, never at the expense of a clear win.
    ///
    /// Walks the pool from the top. Each slot after the first is filled from
    /// the *band* of remaining candidates within `Thresholds
    /// .albumMixScoreTolerance` of whichever remaining candidate currently
    /// ranks best — never from further down, so a photo that clearly
    /// outranks the whole band is never skipped for one that doesn't
    /// (FR-6.1's "a photo the user's taste clearly rates higher never gives
    /// way to variety"). Within that band, the candidate that repeats the
    /// fewest of the axes `MixSignature`/`repetitionCount` track against
    /// what's already selected wins — "among photos the user's taste rates
    /// nearly alike, one unlike those already chosen wins over one more
    /// like them." The very first slot always takes the single best
    /// candidate outright: with nothing chosen yet there is nothing for it
    /// to be a repeat *of*.
    ///
    /// Ties within a band (equal repetition count) resolve to whichever
    /// candidate `band.min` reaches first, i.e. the higher-ranked of the
    /// two — deterministic, and never worse than the plain top-`limit` cut
    /// this replaces.
    private func selectDiverseMix(
        candidates: [Candidate],
        vectors: [[Float]],
        signatures: [MixSignature],
        limit: Int
    ) -> (candidates: [Candidate], vectors: [[Float]]) {
        guard limit > 0 else { return ([], []) }
        guard candidates.count > limit else {
            // The whole pool is "the best set... it can make" — there is
            // nothing to leave out, so nothing to choose between either.
            return (candidates, vectors)
        }

        // The user's two variety standards (FR-11.1), read once for the pick.
        let standards = Adjustments.current
        let tolerance = standards.albumMixScoreTolerance
        let unscored = PreferenceRanker.unscoredOrder()
        let similarity = standards.albumMixQualitativeSimilarityDistance
        var remaining = Array(candidates.indices)
        var selected: [Int] = []
        var selectedSignatures: [MixSignature] = []
        selected.reserveCapacity(limit)

        while selected.count < limit, !remaining.isEmpty {
            let winnerPosition: Int
            if selected.isEmpty {
                winnerPosition = 0
            } else {
                let bestKey = Self.candidateRankKey(candidates[remaining[0]], unscored: unscored)
                var bandEnd = 1
                while bandEnd < remaining.count {
                    let key = Self.candidateRankKey(candidates[remaining[bandEnd]], unscored: unscored)
                    guard key.tier == bestKey.tier, bestKey.score - key.score <= tolerance else { break }
                    bandEnd += 1
                }
                winnerPosition = (0..<bandEnd).min {
                    Self.repetitionCount(of: signatures[remaining[$0]], against: selectedSignatures, similarity: similarity)
                        < Self.repetitionCount(of: signatures[remaining[$1]], against: selectedSignatures, similarity: similarity)
                }!
            }
            let index = remaining.remove(at: winnerPosition)
            selected.append(index)
            selectedSignatures.append(signatures[index])
        }

        return (selected.map { candidates[$0] }, selected.map { vectors[$0] })
    }

    /// Same two-tier ordering `rankedCore`'s own `rankKey` applies to
    /// `PhotoRecord`, restated over `Candidate` — the type `selectDiverseMix`
    /// actually has in hand once `rankedCore` has already built it. Unscored
    /// candidates (tier 0) never enter the same "nearly alike" band as a
    /// scored one (tier 1): the two scales aren't comparable (see
    /// `rankedCore`'s own doc comment), so `selectDiverseMix` compares tiers
    /// before scores, exactly like `rankedCore`'s sort already does.
    private static func candidateRankKey(_ candidate: Candidate, unscored: PreferenceRanker.UnscoredOrder) -> (tier: Int, score: Float) {
        if let score = candidate.preferenceScore {
            (1, score)
        } else {
            (0, unscored.key(aesthetics: candidate.aestheticsScore, isFavorite: candidate.isFavorite))
        }
    }

    /// How much `selected`'s signatures repeat one of `signature`'s axes —
    /// place (graded by how many of FR-5.14's five scales match, see below),
    /// the same season quarter (one point), or a qualitatively similar-enough
    /// already-chosen photo (one point) — FR-6.1's "place, scene, mood,
    /// season, or anything else the app weighs". Lower is more distinct.
    private static func repetitionCount(
        of signature: MixSignature,
        against selected: [MixSignature],
        similarity: Float
    ) -> Double {
        var total = 0.0
        for other in selected {
            // FR-6.1 read with FR-5.14: place must count neither more than
            // season or look, nor less finely than the app knows it. An
            // earlier revision counted each of FR-5.14's five place scales
            // separately (up to +5 for two candidates sharing every one),
            // against +1 each for season and for look, so two candidates
            // from the same region but different towns already outweighed
            // a season or look match on its own — place crowded out every
            // other kind FR-6.1 names. Collapsing that to a flat "any scale
            // matches → +1" over-corrected: it made every pair within a
            // single-country library score the same "place repeats" point
            // (they all share at least `coarse`), so place stopped
            // distinguishing a same-town repeat from a same-country-only
            // pair at all. Counting how many of the five scales match and
            // scaling by a fifth keeps both bounds: matching every scale
            // (the same town, landscape, region, country and network name —
            // as exact a repeat as FR-5.14 can express) is one full point,
            // the same weight season or look each get; matching only the
            // single coarsest shared scale is a fifth of that, so a
            // same-country-different-town pair still counts as far more
            // distinct than an exact repeat.
            let matchingPlaceScales = [
                (signature.placeFine, other.placeFine),
                (signature.placeLandscape, other.placeLandscape),
                (signature.placeRegion, other.placeRegion),
                (signature.placeCoarse, other.placeCoarse),
                (signature.placeNetwork, other.placeNetwork),
            ].filter { candidatePair in
                guard let a = candidatePair.0, let b = candidatePair.1 else { return false }
                return a == b
            }.count
            total += Double(matchingPlaceScales) / 5
            if let quarter = signature.seasonQuarter, quarter == other.seasonQuarter { total += 1 }
            if qualitativeDistance(signature, other) < similarity {
                total += 1
            }
        }
        return total
    }

    /// Combined per-dimension mean-squared distance over the feature print
    /// and every `ScalarTrait`, each block normalized by its own dimension
    /// count first so the feature print's much larger dimensionality can't
    /// drown out the comparatively few scalar traits in a plain concatenated
    /// distance — see `Thresholds.albumMixQualitativeSimilarityDistance`.
    /// This is what makes the mix's "anything else the app weighs" (FR-6.1)
    /// mean the ranker's whole quantified representation of a photo, not a
    /// hand-picked subset of it.
    private static func qualitativeDistance(_ a: MixSignature, _ b: MixSignature) -> Float {
        var distance: Float = 0
        if a.featureVector.count == b.featureVector.count, !a.featureVector.isEmpty {
            distance += vDSP.distanceSquared(a.featureVector, b.featureVector) / Float(a.featureVector.count)
        }
        if a.scalarVector.count == b.scalarVector.count, !a.scalarVector.isEmpty {
            distance += vDSP.distanceSquared(a.scalarVector, b.scalarVector) / Float(a.scalarVector.count)
        }
        return distance
    }

    /// Greedy max-min ordering: start from the top-ranked photo, then always
    /// append the remaining photo whose minimum distance to the last
    /// `albumDiversityWindow` placed photos is largest.
    private func diversityOrdered(_ candidates: [Candidate], vectors: [[Float]]) -> [Candidate] {
        guard candidates.count > 2 else { return candidates }
        let window = Adjustments.current.albumDiversityWindow // FR-11.1

        var remaining = Array(candidates.indices.dropFirst())
        var order = [candidates.indices.first!]

        while !remaining.isEmpty {
            let recent = order.suffix(window)
            var bestPosition = 0
            var bestSeparation = -Float.greatestFiniteMagnitude
            for (position, index) in remaining.enumerated() {
                var separation = Float.greatestFiniteMagnitude
                for placed in recent {
                    separation = min(separation, vDSP.distanceSquared(vectors[index], vectors[placed]))
                }
                if separation > bestSeparation {
                    bestSeparation = separation
                    bestPosition = position
                }
            }
            order.append(remaining.remove(at: bestPosition))
        }
        return order.map { candidates[$0] }
    }

    /// Suggests how many photos belong in the wallpaper album (FR-6.4).
    ///
    /// Three zones, by raw preference score, checked in this order:
    ///
    /// 1. **Bad zone** — scoring like those judged bad (FR-4.7/FR-5.7): at or
    ///    below the bad class's boundary (its mean reached up by
    ///    `Thresholds.verdictClassSpread` σ — see `classBoundary` for why the
    ///    bulk, never the extreme). Never counted, even where this disagrees
    ///    with the great zone below (bad wins).
    /// 2. **Great zone** — scoring like those judged great: at or above the
    ///    great class's boundary (its mean reached down the same way). Always
    ///    counted, with no cap — if the whole library clears it, the album is
    ///    the whole library.
    /// 3. **Middle** — everything neither judgment reaches. Decided by the
    ///    shape of the ranked score curve (Kneedle-style — max deviation from
    ///    the endpoint chord, per Satopää et al. 2011): a curve with enough
    ///    of a knee donates its top stretch; too flat to show one (or too few
    ///    points to show one at all) and the whole doubtful stretch stays out.
    ///
    /// A verdict of either kind shapes the estimate on its own, the moment it
    /// exists — the bad zone needs no great verdicts to exclude, the great
    /// zone needs no bad ones to include, and the middle's knee runs on
    /// whichever zone (or the full curve) is left once the other two have
    /// done their work. Nothing here floors or rounds the result: an honest
    /// zero is reported as zero, never rewritten to something the judgments
    /// or the curve's shape don't support.
    func suggestedAlbumSize() throws -> Int {
        let verdicts = try modelContext.fetch(
            FetchDescriptor<VerdictRecord>(sortBy: [SortDescriptor(\.timestamp)])
        )
        let latest = VerdictCalibration.latestByPhoto(verdicts)

        // Latest verdict per photo wins, valued at the photo's current raw
        // score. Verdicts are keyed device-independently (FR-9.1) while
        // PhotoRecord is keyed locally, so the join runs in memory over the
        // photo table rather than as a `#Predicate`: `judgmentKey` is
        // computed, and the two models live in different stores, neither of
        // which a predicate can span.
        //
        // Same `isNature && !isExcluded` + serving-generation restriction
        // `rankedCore` already applies, and for the same reason (FR-5.2): an
        // ignored photo or one carrying a `preferenceScore` from a different
        // Vision pipeline (never cleared once its `analysisVersion` falls out
        // of the serving generation — see
        // `PreferenceRanker.writePreferenceCache`) must not be weighed into
        // the zones as though it were on equal terms. Resolved once here and
        // handed to `zoneScores` rather than re-read there, so the whole pass
        // judges one generation even if a handover lands mid-computation
        // (see `AnalysisGeneration`).
        let version = AnalysisGeneration.servingVersion(in: modelContext)
        let judged = try modelContext.fetch(FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.isNature && !$0.isExcluded && $0.analysisVersion == version }
        ))
        var good: [Float] = []
        var bad: [Float] = []
        for record in judged {
            guard let score = record.preferenceScore,
                  let isGood = latest[record.judgmentKey] else { continue }
            if isGood {
                good.append(score)
            } else {
                bad.append(score)
            }
        }
        // Class boundaries are mean ± spread, never the extreme: "scores like
        // the photos the user called bad" (FR-6.4) is resemblance to the
        // class, and an extreme lets one judgment overrule all the others —
        // see `Thresholds.verdictClassSpread` for the observed failure and
        // the tuning data. Mean and σ also give every judgment a small,
        // real effect on the boundary, which the same FR demands.
        let badCeiling = Self.classBoundary(bad, reachingUp: true)
        let greatFloor = Self.classBoundary(good, reachingUp: false)

        let (greatScores, middleScores) = try zoneScores(
            badCeiling: badCeiling,
            greatFloor: greatFloor,
            analysisVersion: version
        )
        let middleCount = kneeCount(scores: middleScores)
        let suggestion = greatScores.count + middleCount

        Self.log.info("Album suggestion: good=\(good.count) bad=\(bad.count) badCeiling=\(badCeiling.map { String(format: "%.3f", $0) } ?? "none", privacy: .public) greatFloor=\(greatFloor.map { String(format: "%.3f", $0) } ?? "none", privacy: .public) great=\(greatScores.count) middle=\(middleCount)/\(middleScores.count) suggested=\(suggestion)")
        return suggestion
    }

    /// Where a verdict class's zone ends: its mean, reached out by
    /// `Thresholds.verdictClassSpread` standard deviations toward the rest of
    /// the ranking — up for the bad ceiling, down for the great floor. `nil`
    /// when the class is empty; a single-verdict class has σ = 0, so its
    /// boundary is that one score.
    private static func classBoundary(_ scores: [Float], reachingUp: Bool) -> Float? {
        guard !scores.isEmpty else { return nil }
        let mean = scores.reduce(0, +) / Float(scores.count)
        let variance = scores.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(scores.count)
        let reach = Thresholds.verdictClassSpread * variance.squareRoot()
        return reachingUp ? mean + reach : mean - reach
    }

    /// Walks the ranked, deduplicated candidates best-first, splitting them
    /// into the great zone (score ≥ `greatFloor`, uncapped) and a middle
    /// sample (everything else, down to but excluding `badCeiling`) for the
    /// knee to judge. The walk stops the moment a score reaches `badCeiling`
    /// — nothing at or below it is ever in either returned zone — so cost
    /// scales with how far the bad verdicts reach into the ranking, not with
    /// library size, whenever there is a bad verdict to stop at.
    ///
    /// Without one — no "Both Are Bad" or "Not Wallpaper Material" verdict
    /// yet — the middle zone used to be capped at
    /// `Thresholds.albumSuggestionScanLimit` (500) rather than left to run to
    /// the end of the library. That was a working shortcut FR-6.4 forbids
    /// outright: a user with duels but no explicit bad verdict — "a duel
    /// choice says only which of two photos is the better one, and is no
    /// such judgment" — got a knee computed from only the top 500
    /// score-sorted middle-zone candidates, silently narrowing the pool the
    /// estimate is drawn from. The middle zone is now uncapped exactly like
    /// the great zone already is: the only things that end the walk early
    /// are the genuine boundaries `badCeiling` and the end of the records,
    /// never an arbitrary count. The O(n²) near-duplicate dedupe below does
    /// cost more on a library with neither verdict yet, which is the
    /// correctness FR-6.4 asks for, not a regression to paper over.
    private func zoneScores(
        badCeiling: Float?,
        greatFloor: Float?,
        analysisVersion version: Int
    ) throws -> (great: [Float], middle: [Float]) {
        // Diagnostic timing (FR-8.2) — same rationale as `rankedCore`'s own;
        // this walk is the other O(pool × library) near-duplicate cost
        // `suggestedAlbumSize` pays on the same `RankingClock` bumps.
        let start = ContinuousClock.now
        let fetched = try modelContext.fetch(FetchDescriptor<PhotoRecord>(
            predicate: #Predicate { $0.isNature && !$0.isExcluded && $0.analysisVersion == version }
        ))
        // Unscored records sort to the bottom and simply never match `guard
        // let score`, ending the walk there same as reaching `badCeiling`.
        let records = fetched.sorted { ($0.preferenceScore ?? -.greatestFiniteMagnitude) > ($1.preferenceScore ?? -.greatestFiniteMagnitude) }
        let sameShotDistance = Adjustments.current.nearDuplicateDistance // FR-11.1
        let thresholdSquared = sameShotDistance * sameShotDistance

        var keptVectors: [[Float]] = []
        var great: [Float] = []
        var middle: [Float] = []
        for (index, record) in records.enumerated() {
            guard let score = record.preferenceScore else { break }
            if let badCeiling, score <= badCeiling { break }
            // See `rankedCore`'s identical check for why this is safe and
            // periodic rather than per-record.
            if index % 2000 == 0 { try Task.checkCancellation() }
            let isGreat = greatFloor.map { score >= $0 } ?? false
            guard let data = record.featurePrint else { continue }
            let vector = data.floatVector
            let isNearDuplicate = keptVectors.contains {
                $0.count == vector.count && vDSP.distanceSquared($0, vector) < thresholdSquared
            }
            guard !isNearDuplicate else { continue }
            keptVectors.append(vector)
            if isGreat {
                great.append(score)
            } else {
                middle.append(score)
            }
        }
        Self.log.info("zoneScores: \(records.count) records, \(great.count) great, \(middle.count) middle, in \(ContinuousClock.now - start, privacy: .public)")
        return (great, middle)
    }

    /// How much of a score-descending stretch the ranking's own shape marks
    /// as included — FR-6.4's "where the judgments reach neither way, the
    /// shape of the user's own ranking decides… and where that shape is too
    /// slight to decide, the doubtful stretch stays out of the suggestion."
    /// Knee of the curve, normalized to the unit square with the chord
    /// running (0,1) → (1,0) (Kneedle-style — max deviation from the endpoint
    /// chord, per Satopää et al. 2011). Too few points to show a shape, or a
    /// curve too flat to carry one (e.g. a barely-trained ranker), and none
    /// of the stretch counts — no default stands in for a shape that isn't
    /// there.
    private func kneeCount(scores: [Float]) -> Int {
        guard scores.count > 1, let first = scores.first, let last = scores.last else { return 0 }
        let spread = first - last
        guard spread >= Thresholds.albumSuggestionMinimumSpread else { return 0 }

        var kneeIndex = 0
        var bestDeviation: Float = 0
        let lastIndex = Float(scores.count - 1)
        for (index, score) in scores.enumerated() {
            let x = Float(index) / lastIndex
            let y = (score - last) / spread
            let deviation = abs((1 - x) - y)
            if deviation > bestDeviation {
                bestDeviation = deviation
                kneeIndex = index
            }
        }
        return kneeIndex + 1
    }

    private static let log = Logger(subsystem: "space.remco.Firnlight", category: "FeatureStore")

    /// `badVerdictKeys` is `latestBadVerdictKeys()`'s result, fetched once by
    /// the caller and passed through — never re-fetched here — so scoring a
    /// whole grid's worth of records costs one verdict fetch, not one per row.
    private func candidate(for record: PhotoRecord, badVerdictKeys: Set<String>) -> Candidate {
        Candidate(
            localIdentifier: record.localIdentifier,
            aestheticsScore: record.aestheticsScore,
            isFavorite: record.isFavorite,
            preferenceScore: record.preferenceScore,
            // preferenceScore is the record's raw cached score (nil = unscored).
            isIgnored: record.isExcluded,
            isNotWallpaperMaterial: badVerdictKeys.contains(record.judgmentKey)
        )
    }
}
