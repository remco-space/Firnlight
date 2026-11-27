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
    /// Staged values, by `Standard.rawValue`. Absent means "as applied".
    @State private var drafts: [String: Double] = [:]
    /// Staged label membership, by `"<set>:<label>"`. Absent means "as applied".
    @State private var labelDrafts: [String: Bool] = [:]
    @State private var isWorking = false
    @State private var isConfirmingReturn = false
    @State private var failure: String?
    /// Every label Vision's classifier can produce, for adding to a set.
    @State private var classifierLabels: [String] = []

    private func shown(_ standard: Standard) -> Double {
        drafts[standard.rawValue] ?? applied.value(standard)
    }

    private func isIn(_ set: LabelSet, _ label: String) -> Bool {
        labelDrafts["\(set.rawValue):\(label)"] ?? applied.labels(set).contains(label)
    }

    private var changedStandards: [Standard] {
        Standard.allCases.filter { shown($0) != applied.value($0) }
    }

    /// `"<set>:<label>"` of every staged label whose membership really differs
    /// from what is applied.
    private var changedLabels: [(set: LabelSet, label: String)] {
        labelDrafts.compactMap { key, wanted in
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
                                set: { drafts[standard.rawValue] = standard.clamped($0) }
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
                        setIn: { label, wanted in labelDrafts["\(set.rawValue):\(label)"] = wanted },
                        staged: labelDrafts
                    )
                }
            }

            Section {
                if let consequence = pendingConsequence {
                    Text(consequence.explanation)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Apply \(changeCount == 1 ? "Change" : "\(changeCount) Changes")") { apply() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(isWorking)
                        Button("Discard") { drafts = [:]; labelDrafts = [:] }
                            .disabled(isWorking)
                    }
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
                drafts = [:]
                labelDrafts = [:]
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
                drafts = [:]
                labelDrafts = [:]
                try await AdjustmentEffects.carryOut(container: modelContext.container)
            } catch {
                failure = error.localizedDescription
            }
        }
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
                Text("Ships with \(set.shipped.count) labels")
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
                        Text(label)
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
                Menu("Add a Label…") {
                    ForEach(addable, id: \.self) { label in
                        Button(label) { setIn(label, true) }
                    }
                }
            }
        }
    }
}

/// What has to happen after an adjustment is written: the ranking re-reads it
/// everywhere at once (FR-11.2, "as after any judgment", FR-4.5, FR-5.10).
/// Whatever heavier work the change calls for — re-examining the library,
/// looking it over again — starts itself, from `LibraryCatchUp`'s observation
/// of `Adjustments.didChange`; this is only the part that has to happen in
/// the ranker.
enum AdjustmentEffects {
    @MainActor
    static func carryOut(container: ModelContainer) async throws {
        try await PreferenceRanker(modelContainer: container).reload()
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

    @State private var entries: [PreferenceRanker.TraitEntry] = []
    /// The ids shown, in order — computed on a user act, not on every reload.
    @State private var visibleIDs: [String] = []
    @State private var hasLoaded = false
    /// Why the last read of the ranking failed. The rows already shown stay:
    /// a failure is said beside them, never in their place (FR-8.12).
    @State private var loadError: String?
    /// Why the last switch did not take.
    @State private var switchError: String?
    @State private var order: Order = .counts
    @State private var onlyOff = false

    private var entryByID: [String: PreferenceRanker.TraitEntry] {
        Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var shown: [PreferenceRanker.TraitEntry] {
        let byID = entryByID
        return visibleIDs.compactMap { byID[$0] }
    }

    private var offCount: Int { entries.filter(\.isOff).count }

    /// Fixes which rows are shown and in what order, from the entries as they
    /// are now. Called only on a user act. Every sort ends in the id, so rows
    /// that tie on everything a person can see still have one order.
    private func resort() {
        let visible = entries.filter { !onlyOff || $0.isOff }
        let sorted: [PreferenceRanker.TraitEntry]
        switch order {
        case .name:
            sorted = visible.sorted {
                let byName = $0.name.localizedStandardCompare($1.name)
                if byName != .orderedSame { return byName == .orderedAscending }
                return $0.detail != $1.detail ? $0.detail < $1.detail : $0.id < $1.id
            }
        case .counts:
            sorted = visible.sorted {
                if $0.share != $1.share { return $0.share > $1.share }
                if $0.wouldShare != $1.wouldShare { return $0.wouldShare > $1.wouldShare }
                let byName = $0.name.localizedStandardCompare($1.name)
                if byName != .orderedSame { return byName == .orderedAscending }
                return $0.detail != $1.detail ? $0.detail < $1.detail : $0.id < $1.id
            }
        }
        visibleIDs = sorted.map(\.id)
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
                    ProgressView("Reading your ranking…")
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

    /// Reads the ranking. Re-sorts only the first time (opening the list is
    /// the user's act); later reads refresh each row's numbers in place.
    private func load(resortAfter: Bool = false) async {
        do {
            entries = try await PreferenceRanker(modelContainer: modelContext.container).traitReport()
            loadError = nil
            if !hasLoaded || resortAfter { resort() }
            hasLoaded = true
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func setSwitch(_ entry: PreferenceRanker.TraitEntry, isOn: Bool) {
        Task {
            do {
                try await Adjustments.apply(
                    [Adjustments.Edit(key: Adjustments.switchKey(entry.id), value: isOn ? nil : 1)],
                    container: modelContext.container
                )
                switchError = nil
                try await AdjustmentEffects.carryOut(container: modelContext.container)
                // The user's own act: the list may reorder and filter to it.
                await load(resortAfter: true)
            } catch {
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
                HStack(spacing: 6) {
                    Text(countsText)
                    if let lean = entry.lean, !entry.isOff {
                        Text("·")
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
