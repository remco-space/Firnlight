import SwiftUI
import SwiftData

/// FR-11.1 in Settings: every line the app draws about photos, in the user's
/// own terms, beside the value the app ships with.
///
/// The rows come from `Standard.allCases` — nothing here names a standard —
/// so a line added to that enum appears here with no second edit, which is the
/// only way "a line the app draws and does not show here is a defect" can stay
/// false as the app grows.
///
/// Changes are staged, not live: moving a slider edits a draft, and the
/// footer says what applying the staged changes will set in motion (FR-8.13,
/// FR-11.1: "before the user commits to it") — a re-examination of the whole
/// library is not something a drag should start. "Apply" commits; "Discard"
/// drops the draft. The one command that returns everything to the shipped
/// values asks first, for the same reason.
struct StandardsSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    /// What is in force, kept current from `Adjustments.didChange`.
    @State private var applied = Adjustments.current
    /// Staged values, by `Standard.rawValue`. Absent means "as applied".
    @State private var drafts: [String: Double] = [:]
    @State private var isWorking = false
    @State private var isConfirmingReturn = false
    @State private var failure: String?

    private func shown(_ standard: Standard) -> Double {
        drafts[standard.rawValue] ?? applied.value(standard)
    }

    private var changed: [Standard] {
        Standard.allCases.filter { shown($0) != applied.value($0) }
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

            Section {
                if !changed.isEmpty {
                    Text(Self.consequence(of: changed))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Apply \(changed.count == 1 ? "Change" : "\(changed.count) Changes")") { apply() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(isWorking)
                        Button("Discard") { drafts = [:] }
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
                    .disabled(isWorking || !applied.differsAnywhere)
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
        .confirmationDialog(
            "Return every standard to its shipped value?",
            isPresented: $isConfirmingReturn,
            titleVisibility: .visible
        ) {
            Button("Return to Shipped Values") { returnAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(Self.consequence(of: Standard.allCases.filter { applied.differsFromShipped($0) }) + (applied.switchedOff.isEmpty ? "" : " Traits you switched off in Your Ranking come back on."))
        }
    }

    /// What applying a change to these standards sets in motion — the heaviest
    /// consequence among them (`Standard.Consequence`).
    static func consequence(of standards: [Standard]) -> String {
        switch standards.map(\.consequence).max() {
        case .reexamine:
            "Firnlight will re-examine your whole library in the background. Until it has caught up it keeps showing what it already has, nothing you have judged is touched, and the album follows at your next sync."
        case .refind:
            "Firnlight will look over your library again to admit or drop photos at the new size, and examine any it newly admits. Nothing you have judged is touched, and the album follows at your next sync."
        case .reorder, nil:
            "The grid, the duels and the Export preview change at once. The album follows at your next sync."
        }
    }

    private func apply() {
        let edits = changed.map { standard in
            let value = shown(standard)
            return Adjustments.Edit(
                key: Adjustments.standardKey(standard),
                value: value == standard.shipped ? nil : value
            )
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
                try await AdjustmentEffects.carryOut(container: modelContext.container)
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}

/// One standard: its name, the value in the user's terms, the control, what it
/// decides, and — always — the value the app ships with and whether this
/// differs from it (FR-11.1).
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

            Slider(value: $value, in: standard.range, step: standard.step) {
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
/// carries, whether or not the user's choices have touched it yet.
struct TraitsSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    enum Order: String, CaseIterable, Identifiable {
        case name = "Name"
        case counts = "How much it counts"
        var id: String { rawValue }
    }

    @State private var entries: [PreferenceRanker.TraitEntry] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var order: Order = .counts
    @State private var onlyOff = false
    @State private var filter = ""

    private var shown: [PreferenceRanker.TraitEntry] {
        let needle = filter.trimmingCharacters(in: .whitespaces)
        let visible = entries.filter { entry in
            (!onlyOff || entry.isOff)
                && (needle.isEmpty || entry.name.localizedStandardContains(needle))
        }
        switch order {
        case .name:
            return visible.sorted {
                let byName = $0.name.localizedStandardCompare($1.name)
                return byName == .orderedSame ? $0.detail < $1.detail : byName == .orderedAscending
            }
        case .counts:
            return visible.sorted {
                $0.share != $1.share ? $0.share > $1.share
                    : $0.wouldShare != $1.wouldShare ? $0.wouldShare > $1.wouldShare
                    : $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    private var offCount: Int { entries.filter(\.isOff).count }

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
                TextField("Filter by name", text: $filter)
            }

            Section {
                if let loadError {
                    Text(loadError).foregroundStyle(.red)
                } else if isLoading && entries.isEmpty {
                    ProgressView("Reading your ranking…")
                } else if shown.isEmpty {
                    Text(onlyOff && filter.isEmpty ? "Nothing is switched off." : "Nothing matches.")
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
        // Re-read whenever the ranking moves — a duel, a restore, a scan that
        // brought in places — so the list never describes a ranking that has
        // since changed.
        .task(id: RankingClock.shared.version) { await load() }
    }

    private func load() async {
        do {
            entries = try await PreferenceRanker(modelContainer: modelContext.container).traitReport()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func setSwitch(_ entry: PreferenceRanker.TraitEntry, isOn: Bool) {
        Task {
            do {
                try await Adjustments.apply(
                    [Adjustments.Edit(key: Adjustments.switchKey(entry.id), value: isOn ? nil : 1)],
                    container: modelContext.container
                )
                try await AdjustmentEffects.carryOut(container: modelContext.container)
            } catch {
                loadError = error.localizedDescription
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
