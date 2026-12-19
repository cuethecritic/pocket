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
// ABOUTME: Pocket's own safety rules: the `pocket` section of permissions.json, resolved over built-in words.
// ABOUTME: The built-ins always apply; the file can add words and apps but never take the built-ins away.

import Foundation

/// The `pocket` section of `permissions.json`, as written. Every field is
/// optional: a missing field, or a missing section, keeps the built-in rules.
public struct PocketConfig: Codable, Sendable, Equatable {
    /// Words (or `/regex/`) a tap may never land on, in any app.
    public var neverTap: [String]?
    /// Words that need the owner's approval on the Mac before the tap.
    public var confirmTap: [String]?
    /// Apps where typing is refused and taps must land on known, allowed text.
    public var readOnlyApps: [String]?
    /// Whether a typed value that reads back differently fails the step.
    /// On when absent.
    public var strictTypedText: Bool?

    public init(
        neverTap: [String]? = nil, confirmTap: [String]? = nil,
        readOnlyApps: [String]? = nil, strictTypedText: Bool? = nil
    ) {
        self.neverTap = neverTap
        self.confirmTap = confirmTap
        self.readOnlyApps = readOnlyApps
        self.strictTypedText = strictTypedText
    }
}

/// The rules Pocket enforces, built from the built-ins plus the file.
public struct PocketRules: Sendable, Equatable {
    /// Words a tap never lands on, whatever the file says.
    public static let builtInNeverTap: [String] = [
        "Send", "Reply", "Accept", "Decline", "Certify", "Sign",
        "Transfer", "Pay", "Withdraw",
    ]
    /// Words that always need the owner's approval, whatever the file says.
    public static let builtInConfirmTap: [String] = [
        "Submit", "Confirm", "Post", "Buy", "Order", "Delete",
    ]

    /// Built-ins first, then the file's own words, without repeats.
    public let neverTap: [String]
    public let confirmTap: [String]
    /// Only the file's apps: which apps are read-only is the owner's choice.
    public let readOnlyApps: [String]
    public let strictTypedText: Bool

    /// The rules with no file, or with a file that has no `pocket` section.
    public static let builtIn = PocketRules(config: nil)

    public init(config: PocketConfig?) {
        neverTap = Self.merged(Self.builtInNeverTap, config?.neverTap)
        confirmTap = Self.merged(Self.builtInConfirmTap, config?.confirmTap)
        readOnlyApps = Self.merged([], config?.readOnlyApps)
        strictTypedText = config?.strictTypedText ?? true
    }

    /// The rules for a whole permissions file. A file that failed to load
    /// (nil) gets the built-ins; upstream already keeps every changing tool off
    /// in that case.
    public static func resolve(_ config: PermissionConfig?) -> PocketRules {
        PocketRules(config: config?.pocket)
    }

    /// The `neverTap` entry `text` matches, or nil.
    public func neverTapMatch(_ text: String) -> String? {
        Self.firstMatch(in: text, patterns: neverTap)
    }

    /// The `confirmTap` entry `text` matches, or nil.
    public func confirmTapMatch(_ text: String) -> String? {
        Self.firstMatch(in: text, patterns: confirmTap)
    }

    /// Whether `app` is read-only, compared as the app launchers compare names.
    public func isReadOnly(app: String) -> Bool {
        AppNameKey.contains(readOnlyApps, app)
    }

    /// Labels longer than this many words are read as content (a message
    /// preview, a post), not as a control, so plain words don't match them:
    /// a thread whose preview says "I'll send it" is not a Send button.
    public static let controlLabelMaxWords = 4

    /// The first pattern matching `text`, or nil. A pattern wrapped in slashes
    /// is a case-insensitive regular expression tried on any text. Any other
    /// pattern is a whole word or phrase, case-insensitive, matched only in a
    /// control-sized label: "Pay" matches "Pay now" but not "Display", and not
    /// a long message that mentions paying. A pattern that isn't a valid
    /// regular expression never matches.
    public static func firstMatch(in text: String, patterns: [String]) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        for pattern in patterns {
            let body: String
            if pattern.count > 2, pattern.hasPrefix("/"), pattern.hasSuffix("/") {
                body = String(pattern.dropFirst().dropLast())
            } else {
                let word = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !word.isEmpty, words <= controlLabelMaxWords else { continue }
                body = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}])"
            }
            guard let regex = try? NSRegularExpression(pattern: body, options: [.caseInsensitive]) else { continue }
            if regex.firstMatch(in: text, range: range) != nil { return pattern }
        }
        return nil
    }

    private static func merged(_ base: [String], _ extra: [String]?) -> [String] {
        var seen = Set<String>()
        return (base + (extra ?? [])).filter { item in
            let key = item.lowercased()
            guard !key.trimmingCharacters(in: .whitespaces).isEmpty, !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
    }
}
