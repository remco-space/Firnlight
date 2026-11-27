import Foundation

/// Whether this process is an Xcode preview host rather than the app a user
/// runs.
///
/// A preview of an app target launches the app's own executable
/// (`Firnlight.app/Contents/MacOS/Firnlight`) as the host — same bundle
/// identifier, same sandbox container, so the same stores. Nothing about that
/// is a user's session: it must not open the real stores, scan the library, or
/// write the ranker's weights file, because a preview host cannot be trusted
/// to see Photos the way the app does.
///
/// 2026-11-27: a preview render run while this app's views were being checked
/// started that host; the app's stores were deleted from under it — all 16,337
/// analyzed records removed from the real `default.store` in one transaction by
/// a process of this bundle that RunningBoard shows was launched by the preview
/// and not by the user (see `OrphanGuard` for the half of the fix that stops an
/// empty library answer from being believed in any process). Under previews the
/// stores are in memory, no catch-up starts, and the weights file lives in a
/// temporary directory — a preview can render everything and change nothing
/// real.
nonisolated enum PreviewIsolation {
    static let isActive = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
}
