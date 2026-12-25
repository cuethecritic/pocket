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
// ABOUTME: Which apps Pocket opens only after asking the owner, and which are message apps, where a control with no text may send.
// ABOUTME: Also how loosely two app names are compared, since launch_app opens Spotlight's top hit for a near-miss name.

import Foundation

extension PermissionPolicy {

    /// Apps where an unlabelled control (a paper plane, an arrow) or Return may
    /// send a message to someone.
    public static let messageApps = [
        "Messages", "Mail", "Gmail", "Outlook", "WhatsApp", "Messenger", "Telegram", "Signal", "Slack",
    ]

    /// Whether any app is gated, so a tap on an app's icon must be checked.
    public var hasGatedApps: Bool { !(config?.gatedApps ?? []).isEmpty }

    /// Whether input waits until the app in front is known: a look-only app may
    /// be there, or a gated one the owner was not asked about.
    public var needsFrontApp: Bool { hasLookOnlyApps || hasGatedApps }

    /// Whether opening `app` asks the owner first: a listed name, one holding
    /// the other, or one letter apart. Closer than `appNamesClose`, or short
    /// names ask for unrelated apps ("Chime" for Chrome). A name typed further
    /// off is still caught: `launch_app` checks the top result's own name.
    public func isGated(_ app: String) -> Bool {
        let key = AppNameKey.key(app)
        return (config?.gatedApps ?? []).contains { listed in
            let other = AppNameKey.key(listed), shorter = min(key.count, other.count)
            if key == other { return !key.isEmpty }
            guard shorter >= Self.shortestLooseName else { return false }
            return key.contains(other) || other.contains(key) || Self.editDistance(Array(key), Array(other)) <= 1
        }
    }

    /// Fewest letters of a name that is matched loosely; "IRS" and "Zip" match only themselves.
    static let shortestLooseName = 4

    /// Home Screen folder names one letter from an app's ("Finance", "Binance").
    static let folderNames = ["Finance"]

    /// Whether a Home Screen label names a folder, which opens no app. A name
    /// the owner listed himself is never one.
    public func isFolder(_ label: String) -> Bool {
        AppNameKey.contains(Self.folderNames, label) && !AppNameKey.contains(config?.gatedApps ?? [], label)
    }

    /// Message apps that send from the top right of a compose sheet.
    public static let mailApps = ["Mail", "Gmail", "Outlook"]

    /// Apps whose own name is a near miss of a message app's ("Mail", "Maps").
    static let notMessageApps = ["Maps"]

    /// Whether `app` is a message app.
    public static func isMessageApp(_ app: String) -> Bool {
        !AppNameKey.contains(notMessageApps, app) && messageApps.contains { appNamesClose($0, app) }
    }

    /// Apps that are more than a chat but hold one: Motive's dispatcher messages,
    /// whose send button shows no text.
    static let chatInsideApps = ["Motive"]

    /// Whether `app` holds a chat beside its other screens.
    public static func holdsChat(_ app: String) -> Bool {
        chatInsideApps.contains { appNamesClose($0, app) }
    }

    /// Whether Return in `app` may send what was typed. In a mail app it starts a line.
    public static func returnMaySend(_ app: String) -> Bool {
        (isMessageApp(app) && !AppNameKey.contains(mailApps, app)) || holdsChat(app)
    }

    /// Whether two app names could open the same app from Spotlight: the same
    /// `AppNameKey`, one holding the other (three letters or more), or at most
    /// two letters apart. Erring toward "close" only adds a rule, never drops one.
    public static func appNamesClose(_ first: String, _ second: String) -> Bool {
        let a = AppNameKey.key(first), b = AppNameKey.key(second)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        if min(a.count, b.count) >= 3, a.contains(b) || b.contains(a) { return true }
        return min(a.count, b.count) >= 4 && editDistance(Array(a), Array(b)) <= 2
    }

    /// Levenshtein distance between two letter arrays.
    static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var previous = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let kept = row[j + 1]
                row[j + 1] = x == y ? previous : 1 + min(previous, row[j], row[j + 1])
                previous = kept
            }
        }
        return row[b.count]
    }
}
