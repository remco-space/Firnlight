import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// The app's settings, and the only settings it has.
///
/// FR-8.10 keeps this to what the brief actually asks for, and every section
/// below names its clause: turning the Photos-change alerts back on (FR-1.9),
/// copying judgments off the device and restoring them (FR-7.4), starting a
/// taste over (FR-7.5), and agreeing — or not — to the app looking for newer
/// releases (FR-10.8). There is no "Wi-Fi only", no thermal preference and no
/// album-name field: the app takes those from the system or from the brief,
/// and a setting the requirements don't ask for is one more thing to read and
/// maintain.
///
/// One view, two homes, because the platforms disagree about where settings
/// live: on the Mac it is the standard Settings window behind ⌘, (see
/// `FirnlightApp`), and on iPhone and iPad a sheet from the foot of the Export
/// tab (see `ExportView`) — iOS's own Settings app can only show static
/// strings from a `Settings.bundle`, which could carry neither these switches
/// nor a button.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    /// Mirrors of the stored consent, so the switches redraw when flipped.
    /// Re-read on appearance, because the alert's "Always Allow" writes the
    /// same defaults from somewhere else entirely (FR-1.9).
    @State private var askBeforeCreatingAlbum = true
    @State private var askBeforeChangingAlbum = true

    /// The one checker the whole app shares — the same object the Library
    /// tab's notice reads, so agreeing here is what makes that notice possible
    /// and withdrawing here is what takes it away. Plain `let`: `@Observable`
    /// tracks reads made in `body` whatever holds the reference.
    private let updates = UpdateCheck.shared

    @State private var exportDocument: JudgmentArchiveDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var isWorking = false
    /// The last thing that happened to the judgments — a restore's tally, or a
    /// failure. Never cleared on the way in to the next attempt, so redoing
    /// something moves nothing (FR-8.7).
    @State private var judgmentStatus: String?
    @State private var judgmentFailed = false
    @State private var isConfirmingReset = false

    var body: some View {
        #if os(macOS)
        // The Mac's Settings window is tabbed, as its convention is; the two
        // adjustment surfaces (section 11) are tabs of their own.
        TabView {
            Tab("General", systemImage: "gearshape") { general }
            Tab("Photo Standards", systemImage: "slider.horizontal.3") { StandardsSettingsView() }
            Tab("Your Ranking", systemImage: "list.bullet.rectangle") { TraitsSettingsView() }
        }
        #else
        general
        #endif
    }

    private var general: some View {
        Form {
            #if os(iOS)
            // FR-11.1, FR-11.2: on iPhone and iPad the sheet is one stack, so
            // the two adjustment surfaces are pages of it.
            Section {
                NavigationLink("Photo Standards") { StandardsSettingsView() }
                NavigationLink("Your Ranking") { TraitsSettingsView() }
            } footer: {
                Text("The lines Firnlight draws about your photos, and what your ranking is made of — both yours to change.")
            }
            #endif

            Section {
                Toggle(PhotosChangeKind.createAlbum.settingsLabel, isOn: $askBeforeCreatingAlbum)
                    .onChange(of: askBeforeCreatingAlbum) { _, ask in
                        PhotosChangeConsent.setShouldAsk(.createAlbum, ask)
                    }
                Toggle(PhotosChangeKind.changeAlbum.settingsLabel, isOn: $askBeforeChangingAlbum)
                    .onChange(of: askBeforeChangingAlbum) { _, ask in
                        PhotosChangeConsent.setShouldAsk(.changeAlbum, ask)
                    }
            } header: {
                Text("Changes in Photos")
            } footer: {
                Text("Creating the “\(Thresholds.wallpaperAlbumName)” album and setting what’s in it are the only changes Firnlight ever makes in Photos — your photos themselves are never edited or deleted.")
            }

            Section {
                Button("Copy Judgments to a File…") { exportJudgments() }
                    .disabled(isWorking)
                Button("Restore Judgments from a File…") { isImporting = true }
                    .disabled(isWorking)
                if let judgmentStatus {
                    Text(judgmentStatus)
                        .font(.callout)
                        .foregroundStyle(judgmentFailed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Your Judgments")
            } footer: {
                Text("Your duels, verdicts, ignored photos, album-size standard and adjustments are the one thing Firnlight can’t work out again. A copy restores here or on another device; restoring adds to what’s already here rather than replacing it.")
            }

            Section {
                Toggle("Check for new releases", isOn: Binding(
                    get: { updates.consent == true },
                    set: { updates.setConsent($0) }
                ))
                if let line = updateStatus {
                    Text(line)
                        .font(.callout)
                        .foregroundStyle(updates.lastError == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .available(_, let url) = updates.availability {
                    Link("Open the release page", destination: url)
                }
            } header: {
                Text("Updates")
            } footer: {
                Text("Firnlight is downloaded from GitHub rather than an app store, so nothing tells you a fix exists unless it asks. The check sends nothing about you or your library.")
            }

            Section {
                Button("Start My Taste Over…", role: .destructive) { isConfirmingReset = true }
                    .disabled(isWorking)
            } header: {
                Text("Start Over")
            } footer: {
                Text("Goes: \(JudgmentArchive.resetGoesAway)\n\nStays: \(JudgmentArchive.resetStays)")
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        // The Settings window sizes to its content, and a form of switches is
        // narrower than a settings window should be.
        .frame(minWidth: 420, idealWidth: 480)
        #endif
        .onAppear {
            askBeforeCreatingAlbum = PhotosChangeConsent.shouldAsk(.createAlbum)
            askBeforeChangingAlbum = PhotosChangeConsent.shouldAsk(.changeAlbum)
        }
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: JudgmentArchive.contentType,
            defaultFilename: JudgmentArchive.defaultFilename
        ) { result in
            switch result {
            case .success(let url):
                judgmentFailed = false
                judgmentStatus = "Copied your judgments to “\(url.lastPathComponent)”."
            case .failure(let error):
                // FR-8.12: a copy that didn't happen never reads as one that did.
                judgmentFailed = true
                judgmentStatus = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [JudgmentArchive.contentType]
        ) { result in
            switch result {
            case .success(let url):
                restoreJudgments(from: url)
            case .failure(let error):
                judgmentFailed = true
                judgmentStatus = error.localizedDescription
            }
        }
        // FR-7.5: never by accident. The destructive act is named in the
        // button, asked again here, and the footer above has already said what
        // goes and what stays before the question is put.
        .confirmationDialog(
            "Start your taste over?",
            isPresented: $isConfirmingReset,
            titleVisibility: .visible
        ) {
            Button("Start Over", role: .destructive) { resetTaste() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Goes: \(JudgmentArchive.resetGoesAway)\n\nStays: \(JudgmentArchive.resetStays)")
        }
    }

    private var updateStatus: String? {
        if let error = updates.lastError { return error }
        switch updates.availability {
        case .unknown:
            return updates.consent == true ? nil : "Firnlight hasn’t checked, and won’t until you turn this on."
        case .upToDate:
            return "Firnlight \(AppIdentity.version) is the newest release."
        case .available(let version, _):
            return "Firnlight \(version) is available. You have \(AppIdentity.version)."
        }
    }

    private func exportJudgments() {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let data = try await JudgmentArchive.export(container: modelContext.container)
                exportDocument = JudgmentArchiveDocument(data: data)
                isExporting = true
            } catch {
                judgmentFailed = true
                judgmentStatus = error.localizedDescription
            }
        }
    }

    private func restoreJudgments(from url: URL) {
        isWorking = true
        Task {
            defer { isWorking = false }
            // A file chosen through the importer arrives security-scoped on
            // both platforms; reading it without claiming the scope fails with
            // a permission error the user could do nothing about.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let summary = try await JudgmentArchive.restore(from: data, container: modelContext.container)
                judgmentFailed = false
                judgmentStatus = summary.isEmpty
                    ? "Nothing new — every judgment in that file was already here."
                    : "Restored \(summary.choices) choices, \(summary.verdicts) verdicts and \(summary.ignores) ignored photos"
                        + (summary.corrections > 0 ? ", applied \(summary.corrections) correction\(summary.corrections == 1 ? "" : "s") to choices already here" : "")
                        + (summary.adjustments > 0 ? ", took \(summary.adjustments) adjustment\(summary.adjustments == 1 ? "" : "s")" : "")
                        + (summary.standardAdopted ? ", and adopted its album-size standard." : ".")
                // Restored judgments are judgments: the ranking, the grid, the
                // duel pool and the album suggestion all rest on them (FR-4.5).
                // `JudgmentArchive.restore` only inserts the raw rows — it has
                // no `PreferenceRanker` to train, unlike every other place a
                // judgment is written (the duel flow, the grid's verdict
                // actions — see `CandidateGridView`'s short-lived-ranker
                // rationale). Without this, `RankingClock.shared.bump()` below
                // would only ask every view to re-fetch, and they would all
                // re-fetch the very `PhotoRecord.preferenceScore` this restore
                // never touched — an unchanged ranking under a "Restored N
                // choices…" banner. `prepare()` reads the weights file fresh,
                // notices the judgment count restore just changed, and
                // rebuilds and re-caches scores exactly as a foreign write from
                // another view would (skipped harmlessly when the file added
                // nothing new). Gated on the rows specifically, not
                // `summary.isEmpty`: an archive that only carried an adopted
                // album-size standard (FR-6.12) changed no judgment for
                // `prepare()` to retrain against — `RankingClock.bump()` below
                // still fires unconditionally, which is what
                // `ExportModel.refreshSuggestion` needs to pick the standard
                // up (see its `reloadStrictnessIfChanged`). `summary.corrections`
                // counts too: a choice voided in place by this restore
                // (FR-5.12/FR-9.1) changed what the ranker replays exactly as
                // a newly inserted row would, even though it added none.
                if summary.choices + summary.verdicts + summary.ignores + summary.corrections + summary.adjustments > 0 {
                    try await PreferenceRanker(modelContainer: modelContext.container).prepare()
                }
                RankingClock.shared.bump()
            } catch {
                judgmentFailed = true
                judgmentStatus = error.localizedDescription
            }
        }
    }

    private func resetTaste() {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await JudgmentArchive.resetLearnedTaste(container: modelContext.container)
                judgmentFailed = false
                judgmentStatus = "Your taste has been reset. Ranking starts from your Photos favorites again."
                RankingClock.shared.bump()
            } catch {
                judgmentFailed = true
                judgmentStatus = error.localizedDescription
            }
        }
    }
}

/// The archive as a document, which is all `fileExporter` will carry.
///
/// SDK 27 deprecates `FileDocument` in favor of the `Document` protocol
/// family, which splits reading and writing into separate types. This
/// document conforms only to `WritableDocument`, not the combined `Document`
/// (`ReadableDocument & WritableDocument`): reading was never its job here —
/// the "Restore" side of FR-7.4 goes through `.fileImporter` and
/// `restoreJudgments(from:)` above, which get the chosen file's `URL`
/// directly and have no use for a document wrapped around it. A plain
/// `final class` rather than `@Observable`: `data` is set once at `init` and
/// never mutated — `exportJudgments()` below builds a fresh instance right
/// before presenting the exporter — so there is no changing state for
/// `@Observable` to track. The type itself stays at the project's default
/// `MainActor` isolation (`SWIFT_DEFAULT_ACTOR_ISOLATION`), which makes this
/// an *isolated conformance*: `writableContentTypes` satisfies the protocol's
/// unannotated (nonisolated) requirement as a main-actor member because
/// SwiftUI only ever consults it from the main actor, and the compiler
/// accepts that under approachable concurrency's `InferIsolatedConformances`
/// (`SWIFT_APPROACHABLE_CONCURRENCY`). Only `writer(configuration:)` opts
/// out — see its own comment for why.
final class JudgmentArchiveDocument: WritableDocument {
    static var writableContentTypes: [UTType] { [JudgmentArchive.contentType] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    // `nonisolated`, not the project's default `MainActor`: the closure below
    // captures nothing of `self` and needs none of it, but a closure literal
    // written inside a `MainActor`-isolated function implicitly inherits that
    // isolation (SE-0420) even when it doesn't touch actor state — which then
    // fails to satisfy the `sending FileWrapperDocumentWriter<Data>` return
    // type, since a `MainActor`-isolated closure isn't safe to send off that
    // actor. Opting this one function out keeps the closure isolation-free,
    // which is what "sending" actually requires here.
    nonisolated func writer(configuration: sending WriteConfiguration) -> sending FileWrapperDocumentWriter<Data> {
        FileWrapperDocumentWriter(configuration) { snapshot, _ in
            FileWrapper(regularFileWithContents: snapshot)
        }
    }

    @MainActor
    func snapshot(contentType: UTType) async throws -> sending Data {
        data
    }
}
