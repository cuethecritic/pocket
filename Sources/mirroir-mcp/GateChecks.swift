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
    static let deleteWords: Set<String> = ["delete", "remove", "erase", "trash"]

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

    /// The words that need the owner in `front`: the policy's, and in a
    /// message app "trash", which deletes there.
    static func guardedWords(_ policy: PermissionPolicy, front: FrontApp) -> [String] {
        let inMessages = front.name.map(PermissionPolicy.isMessageApp) ?? false
        return policy.neverTapWords + (inMessages ? ["trash"] : [])
    }

    /// Whether a tap at `point` lands on a mail app's control that shows no
    /// text, which may be its bin. The top left corner, where Back sits, is not one.
    static func mayBeBin(at point: CGPoint, elements: [TapPoint], windowSize: CGSize, front: FrontApp) -> Bool {
        guard let app = front.name, PermissionPolicy.mailApps.contains(where: { PermissionPolicy.appNamesClose($0, app) }),
              PermissionPolicy.isMessageApp(app), !isOnText(point, elements: elements) else { return false }
        return point.x > windowSize.width * (1 - mailSendArea.x) || point.y > windowSize.height * mailSendArea.y
    }

    /// The question for a control in mail app `app` that shows no text.
    static func binQuestion(app: String) -> GateQuestion {
        GateQuestion(
            title: "Tap a button with no text in \(app)?",
            detail: "It may be the bin, archive, flag or move button. Allow for Now covers these and deleting in \(app) "
                + "for one hour. "
                + "Sending still asks.",
            grant: deleteGrant(app))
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

    /// Why a sideways scroll_to is not sent in a message app: it repeats a full
    /// swipe, so one yes could clear several rows. Nil when it may run.
    static func scrollRefusal(_ direction: ScrollDirection, front: FrontApp) -> String? {
        guard direction == .left || direction == .right,
              let app = front.name, PermissionPolicy.isMessageApp(app) else { return nil }
        return "In \(app), scrolling sideways can archive or delete rows one after another. No input was sent. "
            + "Use swipe, which asks the owner."
    }

    /// Why a held finger is not moved in a message app, or nil when it may be.
    static func heldMoveRefusal(front: FrontApp) -> String? {
        guard let app = front.name, PermissionPolicy.isMessageApp(app) else { return nil }
        return "In \(app), a held finger that moves can clear a row with nobody asked. It was not moved. Release it "
            + "with touch(action:\"cancel\") and use swipe or drag, which ask the owner."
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

    /// A stroke shorter than this may still be a tap where it starts, in points.
    static let tapStroke = 100.0

    /// Where a chat's controls begin, below its header, as a fraction of the
    /// window. A send arrow and a reaction show no text.
    static let chatTop = 0.15

    /// Where a mail's send button sits: right of and above these fractions.
    static let mailSendArea = CGPoint(x: 0.7, y: 0.25)

    /// Where Gmail's and Outlook's quick reply sends: right of and below these fractions.
    static let quickReplyArea = CGPoint(x: 0.7, y: 0.5)

    /// Where the send button sits in an app that only holds a chat: right of and below these fractions.
    static let chatInsideSendArea = CGPoint(x: 0.8, y: 0.3)

    /// The tabs of a day in Motive's log, whose round + button sits where a chat sends.
    static let logDayTabs = ["log", "form", "sign", "inspection"]

    /// Whether the screen shows a day of the duty log, not a chat.
    static func showsLogDay(_ elements: [TapPoint]) -> Bool {
        let texts = Set(elements.map { SystemPhrases.fold($0.text).trimmingCharacters(in: .whitespaces) })
        return logDayTabs.allSatisfy(texts.contains)
    }

    /// How a text begins that only a message being written shows, in a message
    /// app or in a share sheet over another app.
    static let composeMarks = ["cc/bcc", "subject", "to:", "new message", "new imessage", "imessage", "text message"]

    /// Whether the screen shows a message being written.
    static func isComposing(_ elements: [TapPoint]) -> Bool {
        elements.contains { element in
            let text = SystemPhrases.fold(element.text).trimmingCharacters(in: .whitespaces)
            return composeMarks.contains { text.hasPrefix($0) }
        }
    }

    /// Whether `point` is on a text of two or more letters or digits. OCR can
    /// read an arrow or a plane as a single one.
    static func isOnText(_ point: CGPoint, elements: [TapPoint]) -> Bool {
        NeverTapGuard.candidates(at: point, in: elements).contains {
            $0.text.filter { $0.isLetter || $0.isNumber }.count >= 2
                && abs($0.tapY - Double(point.y)) <= onTextReach && NeverTapGuard.horizontalGap(point, $0) == 0
        }
    }

    /// How far above or below the control its own row reaches, in points.
    static let rowReach = 30.0

    /// How far above or below the control the message text is looked for, as a
    /// fraction of the window.
    static let messageReach = 0.25

    /// The part of the window under the status bar that names the person or subject.
    static let headerBand = 0.1...0.3

    /// Whether a tap at `point` may send, in a message app or on a message
    /// being written over any other app: on a text holding a send word, or on a
    /// control showing no readable text where that kind of app has its send
    /// button. An app whose name is not exactly a known one gets every area.
    static func maySend(at point: CGPoint, elements: [TapPoint], windowSize: CGSize, front: FrontApp) -> Bool {
        let app = front.name ?? "", composing = isComposing(elements)
        let holdsChat = PermissionPolicy.holdsChat(app)
        guard composing || holdsChat || PermissionPolicy.isMessageApp(app) else { return false }
        let near = NeverTapGuard.candidates(at: point, in: elements)
        if near.contains(where: { NeverTapGuard.matchedWord(in: $0.text, words: sendWords) != nil }) { return true }
        if isOnText(point, elements: elements) { return false }
        let x = point.x / max(windowSize.width, 1), y = point.y / max(windowSize.height, 1)
        if holdsChat, !composing {
            return x >= chatInsideSendArea.x && y >= chatInsideSendArea.y && !showsLogDay(elements)
        }
        let isMail = AppNameKey.contains(PermissionPolicy.mailApps, app)
        let isChat = !isMail && AppNameKey.contains(PermissionPolicy.messageApps, app)
        if !isMail, y >= chatTop { return true }
        if isChat { return false }
        if x >= mailSendArea.x, y <= mailSendArea.y { return true }
        if composing { return x > 1 - mailSendArea.x }
        return AppNameKey.key(app) != AppNameKey.key("Mail") && x >= quickReplyArea.x && y >= quickReplyArea.y
    }

    /// What a question calls the app in front when Pocket has no name for it.
    static let unnamedApp = "the open app"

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
