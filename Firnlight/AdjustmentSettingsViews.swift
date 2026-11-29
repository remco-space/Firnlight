import SwiftUI
import SwiftData
import Vision

/// FR-11.1 in Settings: every line the app draws about photos, in the user's
/// own terms, beside the value the app ships with.
///
/// The rows come from `Standard.allCases` and `LabelSet.allCases` — nothing
/// here names a standard — so a line added to those enums appears here with no
/// second edit, which is the only way "a line the app draws and does not show
/// here is a defect" can stay false as the app grows.
///
/// Changes are staged, not live: moving a slider edits a draft, and the
/// footer says what applying the staged changes will set in motion (FR-8.13,
/// FR-11.1: "before the user commits to it") — a re-examination of the whole
/// library is not something a drag should start. "Apply" commits; "Discard"
/// drops the draft. The one command that returns everything to the shipped
/// values asks first, for the same reason.
struct StandardsSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    /// What is in force, kept current from `Adjustments.didChange` (posted on
    /// the main thread — see `Adjustments.announce`).
    @State private var applied = Adjustments.current
    /// Staged changes, shared and not view state: they survive a switch of Mac
    /// Settings tab or a trip back to the Settings list, and the sheet on
    /// iPhone and iPad can ask before it discards them (`AdjustmentDrafts`).
    private let staged = AdjustmentDrafts.shared
    @State private var isWorking = false
    @State private var isConfirmingReturn = false
    @State private var failure: String?
    /// Every label Vision's classifier can produce, for adding to a set.
    @State private var classifierLabels: [String] = []

    private func shown(_ standard: Standard) -> Double {
        staged.values[standard.rawValue] ?? applied.value(standard)
    }

    private func isIn(_ set: LabelSet, _ label: String) -> Bool {
        staged.labels["\(set.rawValue):\(label)"] ?? applied.labels(set).contains(label)
    }

    private var changedStandards: [Standard] {
        Standard.allCases.filter { shown($0) != applied.value($0) }
    }

    /// `"<set>:<label>"` of every staged label whose membership really differs
    /// from what is applied.
    private var changedLabels: [(set: LabelSet, label: String)] {
        staged.labels.compactMap { key, wanted in
            let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let set = LabelSet(rawValue: parts[0]),
                  wanted != applied.labels(set).contains(parts[1]) else { return nil }
            return (set, parts[1])
        }
    }

    private var changeCount: Int { changedStandards.count + changedLabels.count }

    private var pendingConsequence: Standard.Consequence? {
        (changedStandards.map(\.consequence) + changedLabels.map { $0.set.consequence }).max()
    }

    var body: some View {
        Form {
            Section {
                Text("These are the lines Firnlight draws about your photos. Each shows the value it ships with; move any to suit your library. Nothing changes until you apply.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            ForEach(Standard.Section.allCases) { section in
                Section(section.title) {
                    ForEach(Standard.allCases.filter { $0.section == section }) { standard in
                        StandardRow(
                            standard: standard,
                            value: Binding(
                                get: { shown(standard) },
                                set: { staged.values[standard.rawValue] = standard.clamped($0) }
                            ),
                            appliedValue: applied.value(standard)
                        )
                    }
                }
            }

            ForEach(LabelSet.allCases) { set in
                Section(set.title) {
                    LabelSetEditor(
                        set: set,
                        applied: applied,
                        classifierLabels: classifierLabels,
                        isIn: { isIn(set, $0) },
                        setIn: { label, wanted in staged.labels["\(set.rawValue):\(label)"] = wanted },
                        staged: staged.labels
                    )
                }
            }

            Section {
                if let consequence = pendingConsequence {
                    Text(consequence.explanation)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    // Two rows, not two buttons in one row: a Form row with two
                    // buttons in it fires the row's first action whichever is
                    // pressed — Discard was observed applying the change.
                    Button("Apply \(changeCount == 1 ? "Change" : "\(changeCount) Changes")") { apply() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(isWorking)
                    Button("Discard", role: .destructive) { staged.clear() }
                        .disabled(isWorking)
                }
                if let failure {
                    Text(failure)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Return Every Standard to Its Shipped Value…") { isConfirmingReturn = true }
                    .disabled(isWorking || !applied.standardsDifferAnywhere)
            } footer: {
                Text("Your adjustments are yours, not this device’s: they travel with your judgments, and starting your taste over leaves them as set.")
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 540, minHeight: 420)
        #endif
        .navigationTitle("Photo Standards")
        .onReceive(NotificationCenter.default.publisher(for: Adjustments.didChange)) { _ in
            applied = Adjustments.current
        }
        .onAppear { applied = Adjustments.current }
        .task {
            classifierLabels = ClassifyImageRequest().supportedIdentifiers.map { $0.lowercased() }.sorted()
        }
        .confirmationDialog(
            "Return every standard to its shipped value?",
            isPresented: $isConfirmingReturn,
            titleVisibility: .visible
        ) {
            Button("Return to Shipped Values") { returnAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            let consequences = Standard.allCases.filter { applied.differsFromShipped($0) }.map(\.consequence)
                + LabelSet.allCases.filter { applied.differsFromShipped($0) }.map(\.consequence)
            Text((consequences.max() ?? .reorder).explanation)
        }
    }

    private func apply() {
        var edits = changedStandards.map { standard in
            let value = shown(standard)
            return Adjustments.Edit(
                key: Adjustments.standardKey(standard),
                value: value == standard.shipped ? nil : value
            )
        }
        for (set, label) in changedLabels {
            let wanted = isIn(set, label)
            // Back to its shipped membership is "as shipped", not an override.
            let matchesShipped = wanted == set.shipped.contains(label)
            edits.append(Adjustments.Edit(key: Adjustments.labelKey(set, label), value: matchesShipped ? nil : (wanted ? 1 : 0)))
        }
        commit(edits)
    }

    private func returnAll() {
        isWorking = true
        failure = nil
        Task {
            defer { isWorking = false }
            do {
                try await Adjustments.returnAllToShipped(container: modelContext.container)
                staged.clear()
                try await AdjustmentEffects.carryOut(container: modelContext.container)
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    private func commit(_ edits: [Adjustments.Edit]) {
        isWorking = true
        failure = nil
        Task {
            defer { isWorking = false }
            do {
                try await Adjustments.apply(edits, container: modelContext.container)
                staged.clear()
                try await AdjustmentEffects.carryOut(container: modelContext.container)
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

/// The standards changes the user has staged and not yet applied.
///
/// One shared object rather than state in `StandardsSettingsView`: view state
/// is lost the moment the view leaves the screen — switching to another tab of
/// the Mac's Settings window, or going back to the iPhone's Settings list —
/// and a sheet dismissed over unapplied changes discarded them without a word.
/// Held here they survive both, and `isPending` is what the iPhone and iPad
/// Settings sheet asks before it lets them go (Apple's HIG: a sheet holding
/// unsaved changes asks first).
@MainActor
@Observable
final class AdjustmentDrafts {
    static let shared = AdjustmentDrafts()

    /// Staged values by `Standard.rawValue`. Absent means "as applied".
    var values: [String: Double] = [:]
    /// Staged label membership by `"<set>:<label>"`. Absent means "as applied".
    var labels: [String: Bool] = [:]

    /// Whether anything staged really differs from what is in force.
    var isPending: Bool {
        let applied = Adjustments.current
        let numbers = values.contains { key, value in
            guard let standard = Standard(rawValue: key) else { return false }
            return standard.clamped(value) != applied.value(standard)
        }
        let sets = labels.contains { key, wanted in
            let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let set = LabelSet(rawValue: parts[0]) else { return false }
            return wanted != applied.labels(set).contains(parts[1])
        }
        return numbers || sets
    }

    func clear() {
        values = [:]
        labels = [:]
    }
}

/// One numeric standard: its name, the value in the user's terms, the control,
/// what it decides, and — always — the value the app ships with and whether
/// this differs from it (FR-11.1).
private struct StandardRow: View {
    let standard: Standard
    @Binding var value: Double
    let appliedValue: Double

    private var differsFromShipped: Bool { value != standard.shipped }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent {
                Text(standard.formatted(value))
                    .monospacedDigit()
                    .foregroundStyle(value == appliedValue ? .primary : Color.accentColor)
            } label: {
                Text(standard.title)
            }

            Slider(value: $value, in: standard.sliderRange, step: standard.step) {
                Text(standard.title)
            }
            .labelsHidden()
            .accessibilityValue(standard.formatted(value))

            Text(standard.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("Ships as \(standard.formatted(standard.shipped))")
                    .foregroundStyle(.secondary)
                Spacer()
                if differsFromShipped {
                    Label("Differs from shipped", systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.orange)
                        .imageScale(.small)
                }
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }
}

/// One set of labels: every label in it with a switch, the shipped membership
/// marked, and a menu to add any other label Vision can produce.
private struct LabelSetEditor: View {
    let set: LabelSet
    let applied: AdjustmentSnapshot
    let classifierLabels: [String]
    let isIn: (String) -> Bool
    let setIn: (String, Bool) -> Void
    let staged: [String: Bool]
    @State private var isPicking = false

    /// Shipped, applied and staged labels together, so a label the user just
    /// switched out stays on screen to be switched back before applying.
    private var labels: [String] {
        let prefix = set.rawValue + ":"
        let stagedLabels = staged.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        return Set(set.shipped).union(applied.labels(set)).union(stagedLabels).sorted()
    }

    private var differs: Bool {
        labels.contains { isIn($0) != set.shipped.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(set.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Ships with \(set.shipped.count.counted("label"))")
                    .foregroundStyle(.secondary)
                Spacer()
                if differs {
                    Label("Differs from shipped", systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.orange)
                        .imageScale(.small)
                }
            }
            .font(.caption)
        }
        DisclosureGroup("Labels (\(labels.filter(isIn).count) in this set)") {
            ForEach(labels, id: \.self) { label in
                Toggle(isOn: Binding(get: { isIn(label) }, set: { setIn(label, $0) })) {
                    HStack {
                        Text(LabelSet.displayName(label))
                        if !set.shipped.contains(label) {
                            Text("added")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            let addable = classifierLabels.filter { !labels.contains($0) }
            if !addable.isEmpty {
                Button("Add a Label…") { isPicking = true }
                    .sheet(isPresented: $isPicking) {
                        LabelPicker(set: set, candidates: addable) { setIn($0, true) }
                    }
            }
        }
    }
}

/// Choosing one more label for a set from everything Vision can name: a
/// searchable list in words, since there are over a thousand and a menu of
/// them is not something a person can read.
private struct LabelPicker: View {
    let set: LabelSet
    let candidates: [String]
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matches: [String] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return candidates }
        return candidates.filter { LabelSet.displayName($0).localizedStandardContains(needle) }
    }

    var body: some View {
        NavigationStack {
            List(matches, id: \.self) { label in
                Button {
                    onPick(label)
                    dismiss()
                } label: {
                    HStack {
                        Text(LabelSet.displayName(label))
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .overlay {
                if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, prompt: "Search labels")
            .navigationTitle(set.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 360, minHeight: 420)
        #endif
    }
}

/// What has to happen after an adjustment is written: the ranking re-reads it
/// everywhere at once (FR-11.2, "as after any judgment", FR-4.5, FR-5.10).
/// Whatever heavier work the change calls for — re-examining the library,
/// looking it over again — starts itself, from `LibraryCatchUp`'s observation
/// of `Adjustments.didChange`; this is only the part that has to happen in
/// the ranker.
enum AdjustmentEffects {
    /// Re-reads the ranking and tells every ranked view. `ranker` lets a caller
    /// that already holds a prepared one reuse it — preparing a ranker reads
    /// the whole library.
    @MainActor
    static func carryOut(container: ModelContainer, using ranker: PreferenceRanker? = nil) async throws {
        try await (ranker ?? PreferenceRanker(modelContainer: container)).reload()
        RankingClock.shared.bump()
    }
}

/// FR-11.2 in Settings: what the ranking is made of, and a switch for each
/// part of it.
///
/// The list is the ranker's own report (`PreferenceRanker.traitReport`), so it
/// is complete by construction — every trait, and every place any ranked photo
/// carries (and every place switched off, ranked or not), whether or not the
/// user's choices have touched it yet.
///
/// **Rows move only when the user acts** (FR-8.7). The ranking changes under
/// this list all the time — a duel, background analysis, a place name
/// resolving — and the numbers in each row follow it, but the *order* and the
/// set of rows shown are fixed at the last thing the user did: opening the
/// list, changing how it is ordered or filtered, or flipping a switch. A row
/// whose share changed in the background keeps its place until then.
struct TraitsSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    enum Order: String, CaseIterable, Identifiable {
        case name = "Name"
        case counts = "How much it counts"
        var id: String { rawValue }
    }

    /// The last report of every entry shown or ever shown since the list was
    /// last put in order — the rows' source. Refreshed in place on every read;
    /// an entry that has dropped out of the report (its place no longer on any
    /// ranked photo) keeps its last numbers until the user's next act, rather
    /// than vanishing under the pointer.
    @State private var known: [String: PreferenceRanker.TraitEntry] = [:]
    /// The ids shown, in order — fixed on a user act; entries that appear
    /// later are appended (FR-11.2 "growing as … the library do") and never
    /// reorder what is there (FR-8.7).
    @State private var visibleIDs: [String] = []
    @State private var hasLoaded = false
    /// Switches pressed whose result the ranking has not yet confirmed, by
    /// entry id → whether the user turned it *off*. The control shows the
    /// user's press at once (FR-8.1); the ranking catches up behind it.
    @State private var pendingOff: [String: Bool] = [:]
    /// Set by a user act that should re-put the list in order on the next read.
    @State private var resortOnNextRead = false
    /// The ranking version this view's own change produced, so the read that
    /// follows it does not redo the reload the change already did.
    @State private var ownVersion = -1
    /// One ranker for the life of the view: preparing one reads the whole
    /// library, and every read and every switch would otherwise do it again.
    @State private var ranker: PreferenceRanker?
    /// Why the last read of the ranking failed. The rows already shown stay:
    /// a failure is said beside them, never in their place (FR-8.12).
    @State private var loadError: String?
    /// Why the last switch did not take.
    @State private var switchError: String?
    @State private var order: Order = .counts
    @State private var onlyOff = false

    /// An entry as the user sees it: the ranking's, with any unconfirmed press
    /// applied.
    private func shownEntry(_ id: String) -> PreferenceRanker.TraitEntry? {
        guard let entry = known[id] else { return nil }
        if let off = pendingOff[id], off != entry.isOff { return entry.switched(off: off) }
        return entry
    }

    private var shown: [PreferenceRanker.TraitEntry] { visibleIDs.compactMap(shownEntry) }

    private var offCount: Int { known.keys.compactMap(shownEntry).filter(\.isOff).count }

    private func sorted(_ entries: [PreferenceRanker.TraitEntry], by order: Order) -> [PreferenceRanker.TraitEntry] {
        // Every sort ends in the id, so rows that tie on everything a person
        // can see still have one order.
        entries.sorted {
            if order == .counts {
                if $0.share != $1.share { return $0.share > $1.share }
                if $0.wouldShare != $1.wouldShare { return $0.wouldShare > $1.wouldShare }
            }
            let byName = $0.name.localizedStandardCompare($1.name)
            if byName != .orderedSame { return byName == .orderedAscending }
            return $0.detail != $1.detail ? $0.detail < $1.detail : $0.id < $1.id
        }
    }

    /// Fixes which rows are shown and in what order, from the entries as they
    /// are now. Called only on a user act.
    private func resort() {
        let visible = known.keys.compactMap(shownEntry).filter { !onlyOff || $0.isOff }
        visibleIDs = sorted(visible, by: order).map(\.id)
    }

    var body: some View {
        Form {
            Section {
                Text("Everything Firnlight weighs when it ranks your photos, and how much each part counts in your ranking right now. Switch off anything that latched onto something you never meant; the ranking follows at once, and switching it back on restores exactly what your judgments imply.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Picker("Order by", selection: $order) {
                    ForEach(Order.allCases) { Text($0.rawValue).tag($0) }
                }
                Toggle(offCount == 0 ? "Show only what is switched off" : "Show only what is switched off (\(offCount))", isOn: $onlyOff)
            }

            Section {
                if let notice = switchError ?? loadError {
                    Text(notice)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !hasLoaded && loadError == nil {
                    // FR-8.7: only when the wait is long enough to notice.
                    ProgressView("Reading your ranking…")
                        .shownWhileWaiting()
                } else if shown.isEmpty {
                    Text(onlyOff ? "Nothing is switched off." : "Nothing to show yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(shown) { entry in
                        TraitRow(entry: entry) { isOn in setSwitch(entry, isOn: isOn) }
                    }
                }
            } header: {
                Text("What your ranking is made of")
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 540, minHeight: 420)
        #endif
        .navigationTitle("Your Ranking")
        .onChange(of: order) { resort() }
        .onChange(of: onlyOff) { resort() }
        // Numbers follow the ranking as it moves; the rows' places do not.
        .task(id: RankingClock.shared.version) { await load() }
    }

    private func currentRanker() -> PreferenceRanker {
        if let ranker { return ranker }
        let made = PreferenceRanker(modelContainer: modelContext.container)
        ranker = made
        return made
    }

    /// Reads the ranking into `known`. The first read (opening the list) and a
    /// read after the user's own switch put the rows in order; any other read
    /// refreshes numbers in place and appends rows that are new.
    private func load() async {
        do {
            let ranker = currentRanker()
            // The reload the user's own change already did is not repeated.
            if RankingClock.shared.version != ownVersion { try await ranker.reload() }
            let fresh = try await ranker.traitReport()
            loadError = nil
            merge(fresh)
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func merge(_ fresh: [PreferenceRanker.TraitEntry]) {
        let freshByID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let reorder = !hasLoaded || resortOnNextRead
        let arrivals = fresh.filter { known[$0.id] == nil }

        if reorder {
            known = freshByID
        } else {
            for (id, entry) in freshByID { known[id] = entry }
        }
        hasLoaded = true
        resortOnNextRead = false
        // A press is confirmed once the ranking says what the press asked.
        for (id, off) in pendingOff where freshByID[id]?.isOff == off { pendingOff[id] = nil }

        if reorder {
            resort()
        } else if !arrivals.isEmpty {
            // New to the list: appended after what is there, never inserted
            // among it.
            let wanted = arrivals.filter { !onlyOff || $0.isOff }
            visibleIDs += sorted(wanted, by: order).map(\.id)
        }
    }

    private func setSwitch(_ entry: PreferenceRanker.TraitEntry, isOn: Bool) {
        pendingOff[entry.id] = !isOn
        switchError = nil
        Task {
            do {
                try await Adjustments.apply(
                    [Adjustments.Edit(key: Adjustments.switchKey(entry.id), value: isOn ? nil : 1)],
                    container: modelContext.container
                )
                // The user's own act: the next read may reorder and filter to it.
                resortOnNextRead = true
                try await AdjustmentEffects.carryOut(container: modelContext.container, using: currentRanker())
                ownVersion = RankingClock.shared.version
            } catch {
                pendingOff[entry.id] = nil
                switchError = error.localizedDescription
            }
        }
    }
}

private struct TraitRow: View {
    let entry: PreferenceRanker.TraitEntry
    let onSwitch: (Bool) -> Void

    private var countsText: String {
        if entry.isOff {
            return "Off — would count \(percent(entry.wouldShare))"
        }
        return entry.share == 0 ? "Not counting yet" : "Counts \(percent(entry.share))"
    }

    private func percent(_ share: Double) -> String {
        share > 0 && share < 0.01 ? "under 1%" : share.formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        Toggle(isOn: Binding(get: { !entry.isOff }, set: { onSwitch($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text(entry.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                // One line each, so a long lean never wraps beside the share.
                VStack(alignment: .leading, spacing: 0) {
                    Text(countsText)
                    if let lean = entry.lean, !entry.isOff {
                        Text(lean)
                    }
                }
                .font(.caption)
                .foregroundStyle(entry.isOff ? .orange : .secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Photo Standards") {
    StandardsSettingsView()
        .modelContainer(for: [AdjustmentRecord.self], inMemory: true)
}

#Preview("Trait rows") {
    Form {
        Section("What your ranking is made of") {
            TraitRow(entry: .init(id: "trait:favorite", name: "Favorites", detail: "Whether you have hearted the photo in Photos.",
                                  kind: .trait, share: 0.18, wouldShare: 0.18, lean: "For favorites", isOff: false)) { _ in }
            TraitRow(entry: .init(id: "trait:season", name: "Time of year", detail: "The season the photo was taken in, for where on Earth it was taken.",
                                  kind: .trait, share: 0, wouldShare: 0.41, lean: nil, isOff: true)) { _ in }
            TraitRow(entry: .init(id: "place:coarse:Georgia", name: "Georgia", detail: "Country",
                                  kind: .place(.coarse), share: 0, wouldShare: 0.07, lean: nil, isOff: true)) { _ in }
            TraitRow(entry: .init(id: "place:fine:Georgia", name: "Georgia", detail: "Town or park",
                                  kind: .place(.fine), share: 0.004, wouldShare: 0.004, lean: "Against photos from here", isOff: false)) { _ in }
        }
    }
    .formStyle(.grouped)
}

#Preview("Your Ranking") {
    TraitsSettingsView()
        .modelContainer(
            for: [PhotoRecord.self, PlaceNameRecord.self, ChoiceRecord.self, VerdictRecord.self,
                  IgnoreRecord.self, AdjustmentRecord.self],
            inMemory: true
        )
}
