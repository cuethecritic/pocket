/*
 * Copyright 2026 Async-IO.org
 *
 * Licensed under the Apache License, Version 2.0 (the "License"); you may not
 * use this file except in compliance with the License. You may obtain a copy of
 * the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations under
 * the License.
 */
// ABOUTME: Follows one wait for text: ends it early once the phone is out of reach, and counts what its looks saw.
// ABOUTME: The counts go to the debug log, with no screen text, to show whether the picture had stopped updating.

import Foundation
import HelperLib

/// What the looks of one `wait_for` had in common.
///
/// A wait that runs out has two very different causes: the text never came, or
/// the picture of the phone stopped updating while the phone moved on. The
/// counts tell them apart: a wait whose looks never changed, followed at once
/// by a quick look that did, was watching an old picture.
struct WaitWatch {

    /// How long the session must stay unreachable before a wait gives up. A
    /// session drops for a moment while it reconnects, and that is waited out.
    static let unreachableSeconds: Double = 3

    /// A wait shorter than this is not worth a log line.
    static let loggedFromSeconds: Double = 3

    /// The pause before the quick look taken after a wait ran out.
    static let quickLookDelayUs: useconds_t = 300_000

    private(set) var looks = 0
    private(set) var changes = 0
    private(set) var looksInFront = 0
    private var lastTexts: [String]?
    private var unreachableSince: Double?

    /// Count one look at the screen. `texts` is nil when it could not be read.
    /// Returns whether the screen read differently from the look before.
    @discardableResult
    mutating func saw(_ texts: [String]?, inFront: Bool) -> Bool {
        looks += 1
        if inFront { looksInFront += 1 }
        guard let texts else { return false }
        defer { lastTexts = texts }
        guard let lastTexts, lastTexts != texts else { return false }
        changes += 1
        return true
    }

    /// Whether the session has been in a state nothing can be read from for
    /// `unreachableSeconds` in a row, `now` being seconds on any steady clock.
    mutating func isUnreachable(_ state: WindowState, now: Double) -> Bool {
        guard state != .connected else {
            unreachableSince = nil
            return false
        }
        let since = unreachableSince ?? now
        unreachableSince = since
        return now - since >= Self.unreachableSeconds
    }

    /// The log line for a wait that took `seconds`. `quickLookChanged` is nil
    /// when no quick look was taken.
    func summary(found: Bool, seconds: Double, quickLookChanged: Bool?) -> String {
        let end = found ? "found" : "ran out"
        let quick = quickLookChanged.map { "; quick look after: \($0 ? "changed" : "the same")" } ?? ""
        return "\(end) after \(String(format: "%.1f", seconds))s, looks=\(looks) changes=\(changes) "
            + "in_front=\(looksInFront)\(quick)"
    }

    /// Why a wait stopped before its time: what the window says, and that
    /// nothing after it ran.
    static func unreachableMessage(targetName: String, state: WindowState, block: SessionBlock?) -> String {
        let reason: String
        switch state {
        case .notRunning: reason = "iPhone Mirroring is closed"
        case .minimized: reason = "the '\(targetName)' window is minimized"
        case .noWindow: reason = "the '\(targetName)' window is gone"
        case .paused, .connected:
            reason = block.map { "the window says: \($0.said)" } ?? "the session is paused"
        }
        return "Stopped waiting: the phone's screen can't be reached (\(reason)). "
            + "The user may have picked up the phone. The steps after this one did not run. "
            + "Read the screen before going on; do not assume the last action was saved."
    }
}
