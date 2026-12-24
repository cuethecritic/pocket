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
// ABOUTME: The questions Pocket's gates ask: opening a gated app, tapping a guarded word, sending a message, first input in a look-only app.
// ABOUTME: Pure wording and matching; OwnerGate shows the question and remembers standing yeses.

import CoreGraphics
import Foundation
import HelperLib

enum GateChecks {

    // MARK: - Opening an app

    /// Whether `app` may open: `policy`'s own check, then, for a gated app,
    /// the owner's yes, which lasts the session. With `asks` false only a yes
    /// already given counts: for a caller holding a screen that must not wait.
    static func open(
        _ app: String, policy: PermissionPolicy, gate: OwnerGate = .shared, asks: Bool = true
    ) -> PermissionDecision {
        if case .denied(let reason) = policy.checkAppLaunch(app) { return .denied(reason: reason) }
        guard policy.isGated(app) else { return .allowed }
        let scope = "open:" + AppNameKey.key(app)
        guard asks else {
            return gate.holds(scope) ? .allowed : .denied(reason:
                "\(app) opens only after the owner allows it. Open it with launch_app under that name, which asks him.")
        }
        let question = GateQuestion(
            title: "Open an app?",
            detail: "Claude wants to open \(GateQuestion.quoted(app)) on your iPhone. "
                + "Allow covers opening it for the rest of this session. Sending, paying and deleting still ask.",
            grant: .init(scope: scope, seconds: OwnerGate.sessionSeconds, byDefault: true))
        let refusal = "\(app) opens only after the owner allows it on the Mac, and nothing here can ask him. "
            + "No input was sent. " + AgentInstruction.waitForUser
        if let stopped = gate.stop(refusal, asking: question) { return .denied(reason: stopped) }
        return .allowed
    }

    // MARK: - A guarded word

    /// The words a standing yes can cover, for one app and one hour.
    static let deleteWords: Set<String> = ["delete", "remove", "erase"]

    /// Words that make a delete too big for a standing yes.
    static let bigDeleteWords = ["account", "all", "everything"]

    /// The question for a tap on a control showing `texts`, which hold the
    /// guarded `words`. "Allow for Now" is offered only when every one of them
    /// is a delete word and nothing says account or all.
    static func wordQuestion(texts: [String], words: [String], app: String?) -> GateQuestion {
        let place = app.map { " in \($0)" } ?? ""
        let onlyDeletes = !words.isEmpty && words.allSatisfy(deleteWords.contains)
            && !texts.contains { NeverTapGuard.matchedWord(in: $0, words: bigDeleteWords) != nil }
        var grant: GateQuestion.Grant?
        if let app, onlyDeletes { grant = deleteGrant(app) }
        return GateQuestion(
            title: "Tap a \(onlyDeletes ? "delete" : "guarded") button\(place)?",
            detail: "Claude wants to tap \(GateQuestion.quoted(texts.joined(separator: " / "))) on your iPhone."
                + (grant == nil ? "" : " Allow for Now covers deleting\(place) for one hour."),
            grant: grant)
    }

    /// The standing yes for deletes in `app`.
    static func deleteGrant(_ app: String) -> GateQuestion.Grant {
        .init(scope: "delete:" + AppNameKey.key(app), seconds: OwnerGate.forNowSeconds, byDefault: false)
    }

    // MARK: - Swiping a row

    /// How much of the window's width a sideways stroke crosses to count as a
    /// full swipe, which archives or deletes a row with no button shown.
    static let fullSwipeFraction = 0.4

    /// A stroke starting this close to the left edge goes back, in points.
    static let backGestureEdge = 30.0

    /// Whether a stroke in message app `front` may archive or delete a row.
    static func maySwipeAway(from: CGPoint, to: CGPoint, width: CGFloat, front: FrontApp) -> Bool {
        guard let app = front.name, PermissionPolicy.isMessageApp(app) else { return false }
        let across = abs(to.x - from.x), down = abs(to.y - from.y)
        return across >= width * fullSwipeFraction && across > 2 * down && Double(from.x) > backGestureEdge
    }

    /// The question for a full swipe over the row showing `row`.
    static func swipeQuestion(app: String, row: String) -> GateQuestion {
        GateQuestion(
            title: "Swipe a row away in \(app)?",
            detail: "A full swipe can archive or delete it: \(GateQuestion.quoted(row)). "
                + "Allow for Now covers deleting in \(app) for one hour.",
            grant: deleteGrant(app))
    }

    // MARK: - Sending a message

    /// Words on a button that sends.
    static let sendWords = ["send"]

    /// How far from a text's center a tap is still on the text, in points.
    static let onTextReach = 14.0

    /// Where a chat's send button sits: right of and below these fractions.
    static let chatSendArea = CGPoint(x: 0.6, y: 0.3)

    /// Where a mail's send button sits: right of and above these fractions.
    static let mailSendArea = CGPoint(x: 0.7, y: 0.25)

    /// Text only a mail being written shows.
    static let composeMarks = ["cc/bcc", "subject"]

    /// How far above or below the control its own row reaches, in points.
    static let rowReach = 30.0

    /// How far above or below the control the message text is looked for, as a
    /// fraction of the window.
    static let messageReach = 0.25

    /// The part of the window under the status bar that names the person or subject.
    static let headerBand = 0.1...0.3

    /// Whether a tap at `point` in a message app may send: on a text holding a
    /// send word, or on a control showing no readable text where that kind of
    /// app has its send button (anywhere, while a mail is being written).
    static func maySend(at point: CGPoint, elements: [TapPoint], windowSize: CGSize, front: FrontApp) -> Bool {
        guard let app = front.name, PermissionPolicy.isMessageApp(app) else { return false }
        let near = NeverTapGuard.candidates(at: point, in: elements)
        if near.contains(where: { NeverTapGuard.matchedWord(in: $0.text, words: sendWords) != nil }) { return true }
        let onText = near.contains {
            $0.text.contains { $0.isLetter || $0.isNumber }
                && abs($0.tapY - Double(point.y)) <= onTextReach && NeverTapGuard.horizontalGap(point, $0) == 0
        }
        if onText { return false }
        let x = point.x / max(windowSize.width, 1), y = point.y / max(windowSize.height, 1)
        guard AppNameKey.contains(PermissionPolicy.mailApps, app) else { return x >= chatSendArea.x && y >= chatSendArea.y }
        if x >= mailSendArea.x, y <= mailSendArea.y { return true }
        return x > 1 - mailSendArea.x && elements.contains { element in
            let text = SystemPhrases.fold(element.text)
            return composeMarks.contains { text.hasPrefix($0) }
        }
    }

    /// What a possible send says when it cannot be asked.
    static func sendText(app: String) -> String {
        "In \(app), this may send a message, and only the owner allows that. No input was sent. "
            + "Show him the message and who it goes to, and ask him to send it."
    }

    /// The text that names who a message goes to: the top of the screen,
    /// without the status bar.
    static func header(_ elements: [TapPoint], windowHeight: Double) -> [TapPoint] {
        inReadingOrder(elements).filter { headerBand.contains($0.tapY / max(windowHeight, 1)) }
    }

    /// `elements` with text, top to bottom and left to right.
    static func inReadingOrder(_ elements: [TapPoint]) -> [TapPoint] {
        elements.filter { $0.text != CoreMLElementDetector.iconLabel }
            .sorted { $0.tapY == $1.tapY ? $0.tapX < $1.tapX : $0.tapY < $1.tapY }
    }

    /// The question for a possible send: who is at the top of the screen, and
    /// the text around the control (all of it, for a key). Lower down on the
    /// screen the draft is the last text, so a long thread is cut at its start.
    static func sendQuestion(
        app: String, at point: CGPoint?, elements: [TapPoint], windowHeight: Double, typed: String? = nil
    ) -> GateQuestion {
        let headerEnd = windowHeight * headerBand.upperBound
        let atTop = point.map { Double($0.y) <= headerEnd } ?? false
        let body = inReadingOrder(elements).filter { text in
            guard text.tapY > headerEnd else { return false }
            guard let point, !atTop else { return true }
            return abs(text.tapY - Double(point.y)) <= windowHeight * messageReach
        }
        let line: ([TapPoint]) -> String = { $0.map(\.text).joined(separator: " ") }
        return GateQuestion(
            title: "Send in \(app)?",
            detail: "This may send a message."
                + (typed.map { "\nClaude types: \(GateQuestion.quoted($0))" } ?? "")
                + "\nTop of the screen: \(GateQuestion.quoted(line(header(elements, windowHeight: windowHeight))))"
                + "\nMessage area: \(GateQuestion.quoted(line(body), keepingEnd: !atTop))")
    }

    /// Keys that, with Command, only edit, move or go Home; any other Command
    /// combination in a message app may be its send shortcut.
    static let safeCommandKeys: Set<String> = [
        "a", "b", "c", "i", "u", "v", "x", "z", "h", "1", "2", "3", "left", "right", "up", "down",
        "shift", "option", "alt", "command", "cmd",
    ]

    /// Whether `keys` pressed together may be a send shortcut.
    static func maySendChord(_ keys: [String]) -> Bool {
        let names = keys.map { $0.lowercased() }
        guard names.contains("command") || names.contains("cmd") || names.contains("control") || names.contains("ctrl")
        else { return false }
        return !names.allSatisfy(safeCommandKeys.contains)
    }

    // MARK: - Look-only apps

    /// The question for the first input in look-only `app`.
    static func lookOnlyQuestion(app: String) -> GateQuestion {
        GateQuestion(
            title: "Let Claude tap in a look-only app?",
            detail: "Claude wants to tap, type or swipe in \(GateQuestion.quoted(app)). Allow covers the rest of "
                + "this session. Paying, sending and deleting still ask.",
            grant: .init(scope: "input:" + AppNameKey.key(app), seconds: OwnerGate.sessionSeconds, byDefault: true))
    }
}
