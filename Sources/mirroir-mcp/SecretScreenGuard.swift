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
// ABOUTME: Tells a screen that asks for a passcode, password or sign-in code, and a passcode keypad, from one screen read.
// ABOUTME: Typing and key presses are refused on such a screen, and taps on a passcode keypad: the owner enters secrets himself.

import Foundation
import HelperLib

/// Secrets are the owner's to enter: an AI app handed a passcode, or one that
/// guesses, must not be able to type it. The words of a prompt come from
/// `## Secret Entry` in `system-phrases.md`; a passcode keypad is told by the
/// letters iOS prints under its digits, since a keypad's digits alone are
/// also any number on the screen.
enum SecretScreenGuard {

    /// The letters under the 2 to 9 keys of every iOS number pad.
    static let keypadLetters: Set<String> = ["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"]

    /// How many of `keypadLetters` a screen shows before it counts as a keypad:
    /// half, so a keypad partly covered or misread still counts.
    static let keypadThreshold = 4

    /// Fragments of a secret prompt, folded.
    static var secretPhrases: [String] { SystemPhrases.live.phrases(.secretEntry) }

    /// Whether `elements` show a prompt for a passcode, password or code.
    static func showsSecretEntry(_ elements: [TapPoint]) -> Bool {
        let phrases = secretPhrases
        let asks = elements.contains { element in
            let text = SystemPhrases.fold(element.text)
            return phrases.contains { SystemPhrases.matches(text, pattern: $0) }
        }
        return asks || showsKeypad(elements)
    }

    /// How many of the ten digits, each read as an element of its own, make
    /// a number pad drawn without letters (an app's own PIN pad).
    static let digitThreshold = 8

    /// Whether `elements` show iOS's number pad, with letters under its digits.
    static func showsKeypad(_ elements: [TapPoint]) -> Bool {
        let shown = Set(elements.map { SystemPhrases.fold($0.text).trimmingCharacters(in: .whitespaces) })
        return shown.intersection(keypadLetters).count >= keypadThreshold
    }

    /// Whether `elements` show the digits alone, each its own element: an
    /// app's PIN pad, but also a chart's hour ticks (Motive's log grid), so it
    /// counts only under a secret prompt.
    static func showsDigitPad(_ elements: [TapPoint]) -> Bool {
        let shown = Set(elements.map { SystemPhrases.fold($0.text).trimmingCharacters(in: .whitespaces) })
        return shown.filter { $0.count == 1 && $0.first?.isNumber == true }.count >= digitThreshold
    }

    /// Whether `elements` show a number pad under a secret prompt: the phone's
    /// passcode, or an app's PIN. A dialer's keypad asks for nothing.
    static func showsPasscodeKeypad(_ elements: [TapPoint]) -> Bool {
        guard showsKeypad(elements) || showsDigitPad(elements) else { return false }
        let phrases = secretPhrases
        return elements.contains { element in
            let text = SystemPhrases.fold(element.text)
            return phrases.contains { SystemPhrases.matches(text, pattern: $0) }
        }
    }

    /// Why typing or a key press is refused on a secret prompt.
    static let keyRefusal = "The phone shows a passcode, password or code prompt. Pocket never types "
        + "or presses keys on one: the owner enters secrets himself. No input was sent. "
        + AgentInstruction.waitForUser

    /// Why a tap is refused on a passcode keypad.
    static let tapRefusal = "The phone shows a passcode keypad. Pocket never taps one: the owner "
        + "enters his passcode himself. No input was sent. " + AgentInstruction.waitForUser

    /// Why typing or a key press is refused when the screen could not be read.
    static func unreadableRefusal(reason: String) -> String {
        "The screen could not be read (\(reason)), so Pocket cannot tell that it is not a passcode or "
            + "password prompt. No input was sent. Retry once the screen reads (describe_screen)."
    }
}
