import Foundation
import SwiftData

/// One of the user's own adjustments (FR-11.1, FR-11.2): a standard moved off
/// its shipped value, or a trait / place switched off.
///
/// Held in the **judgments store** beside choices, verdicts and ignores, because
/// section 9 gives an adjustment the same cross-device meaning a judgment has
/// ("one made on one device counts on all of them", FR-9.1) and FR-7.4 copies
/// it off the device with them. The shape is the same CloudKit-ready one those
/// records have — every attribute defaulted, nothing `@Attribute(.unique)` — so
/// that when the iCloud transport the brief parks (section 9) becomes possible,
/// flipping the judgments store to `.automatic` carries adjustments with
/// everything else and nothing here has to be reshaped.
///
/// **One row per key, latest write wins.** `key` names what is adjusted (see
/// `Adjustments.standardKey` / `switchKey`); `timestamp` says when it was last
/// written, which is the whole merge rule: when two devices disagree, the later
/// write is the user's current word (`JudgmentArchive.restore` applies the same
/// rule to a file). `isCleared` is a write that says "back to the shipped
/// value" — a row rather than a deletion, so that clearing travels and wins
/// over an older value on another device exactly as setting one does.
///
/// `value` is the standard's own number, in its own units; for a switch it is 1
/// (off) and the row is cleared to turn it back on.
@Model
final class AdjustmentRecord {
    var key: String = ""
    var value: Double = 0
    var isCleared: Bool = false
    var timestamp: Date = Date.distantPast

    init(key: String, value: Double, isCleared: Bool, timestamp: Date) {
        self.key = key
        self.value = value
        self.isCleared = isCleared
        self.timestamp = timestamp
    }
}
