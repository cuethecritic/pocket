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
// ABOUTME: Refuses a tap that lands on text naming a never-tap word (Delete, Pay, Sign out...), or an ask-first word in the front app.
// ABOUTME: Pure matching over one screen read; BlockedAppTapGuard reads the screen and calls it for every kind of tap.

import CoreGraphics
import Foundation
import HelperLib

/// Words decide what a tap would do: a tap on "Delete Account", "Pay $40" or
/// "Sign Out" changes something no later call can undo. A tap is refused when
/// the text under its point, or the label it names, holds one of the words as
/// a whole word, in any case. `/regex/` patterns from `skipElements` match as
/// regular expressions, as the explorer reads them.
///
/// Only text is read: a control drawn as an icon alone (a bin, a paper plane)
/// carries no word, so its confirmation sheet ("Delete", "Send") is what stops it.
enum NeverTapGuard {

    /// How far beside a text's edge a tap still lands on its control, in points.
    static let horizontalSlack = 16.0

    /// How far above or below a text's center a tap lands on its control: half
    /// of iOS's 44-point minimum touch target.
    static let verticalReach = 22.0

    /// Width a text is assumed to take per character when OCR gave no width.
    static let pointsPerCharacter = 8.0

    /// The first of `words` that `text` holds, or nil.
    static func matchedWord(in text: String, words: [String]) -> String? {
        let folded = SystemPhrases.fold(text).replacingOccurrences(of: "-", with: " ")
        let range = NSRange(folded.startIndex..., in: folded)
        for word in words {
            let body: String
            if word.count > 2, word.hasPrefix("/"), word.hasSuffix("/") {
                body = String(word.dropFirst().dropLast())
            } else {
                let plain = SystemPhrases.fold(word).trimmingCharacters(in: .whitespaces)
                guard !plain.isEmpty else { continue }
                body = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: plain) + "(?![\\p{L}\\p{N}])"
            }
            guard let regex = try? NSRegularExpression(pattern: body, options: [.caseInsensitive]) else { continue }
            if regex.firstMatch(in: folded, range: range) != nil { return word }
        }
        return nil
    }

    /// Every one of `words` that `text` holds.
    static func matchedWords(in text: String, words: [String]) -> [String] {
        words.filter { matchedWord(in: text, words: [$0]) != nil }
    }

    /// How far `point` is, across, from `element`'s text: 0 inside it.
    static func horizontalGap(_ point: CGPoint, _ element: TapPoint) -> Double {
        let halfWidth = (element.width ?? Double(element.text.count) * pointsPerCharacter) / 2
        return max(0, abs(Double(point.x) - element.tapX) - halfWidth)
    }

    /// The texts whose control `point` may land on: every text within
    /// `horizontalSlack` of it, and the nearest text on its row, since iOS
    /// buttons and rows reach far past their text (a full-width "Sign Out").
    /// Two buttons side by side ("Cancel", "Delete") each keep their own half.
    static func candidates(at point: CGPoint, in elements: [TapPoint]) -> [TapPoint] {
        let row = elements.filter {
            $0.text != CoreMLElementDetector.iconLabel && abs(Double(point.y) - $0.tapY) <= verticalReach
        }
        let near = row.filter { horizontalGap(point, $0) <= horizontalSlack }
        let nearest = row.min { horizontalGap(point, $0) < horizontalGap(point, $1) }
        return near + (nearest.map { [$0] } ?? [])
    }

    /// The refusal for a tap at `point` on the screen `elements` show, or nil
    /// when no text it may land on holds a never-tap or ask-first word.
    static func refusal(
        at point: CGPoint, elements: [TapPoint], neverTap: [String], askFirst: [String], app: String?
    ) -> String? {
        for element in candidates(at: point, in: elements) {
            if let reason = refusal(text: element.text, neverTap: neverTap, askFirst: askFirst, app: app) {
                return "The tap at (\(Int(point.x)), \(Int(point.y))) lands on '\(element.text)'. \(reason)"
            }
        }
        return nil
    }

    /// The refusal for tapping a control whose text is `text`, or nil.
    static func refusal(text: String, neverTap: [String], askFirst: [String], app: String?) -> String? {
        if let word = matchedWord(in: text, words: neverTap) {
            return "'\(word)' is a never-tap word: Pocket never taps a control that deletes, pays, "
                + "moves money, buys, subscribes or signs out. No input was sent. "
                + AgentInstruction.waitForUser
        }
        if let word = matchedWord(in: text, words: askFirst) {
            return "In \(app ?? "this app"), '\(word)' is a control only the owner taps (it signs a record "
                + "or reaches another person). No input was sent. Ask the owner to tap it on the phone himself."
        }
        return nil
    }
}
