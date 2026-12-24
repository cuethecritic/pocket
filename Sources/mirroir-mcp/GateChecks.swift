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
    /// the owner's yes, which lasts the session.
    static func open(_ app: String, policy: PermissionPolicy, gate: OwnerGate = .shared) -> PermissionDecision {
        if case .denied(let reason) = policy.checkAppLaunch(app) { return .denied(reason: reason) }
        guard policy.isGated(app) else { return .allowed }
        let question = GateQuestion(
            title: "Open \(app)?",
            detail: "Claude wants to open \(GateQuestion.quoted(app)) on your iPhone. "
                + "Allow covers opening it for the rest of this session. Sending, paying and deleting still ask.",
            grant: .init(scope: "open:" + AppNameKey.key(app), seconds: OwnerGate.sessionSeconds, byDefault: true))
        let refusal = "\(app) opens only after the owner allows it on the Mac, and nothing here can ask him. "
            + "No input was sent. " + AgentInstruction.waitForUser
        if let stopped = gate.stop(refusal, asking: question) { return .denied(reason: stopped) }
        return .allowed
    }

    // MARK: - A guarded word

    /// The words a standing yes can cover, for one app and one hour.
    static let deleteWords: Set<String> = ["delete", "remove", "erase"]

    /// The question for a tap `refusal` stops because its text holds a guarded word.
    static func wordQuestion(text: String, word: String?, app: String?) -> GateQuestion {
        let place = app.map { " in \($0)" } ?? ""
        var grant: GateQuestion.Grant?
        if let app, let word, deleteWords.contains(word) {
            grant = .init(scope: "delete:" + AppNameKey.key(app), seconds: OwnerGate.forNowSeconds, byDefault: false)
        }
        return GateQuestion(
            title: "Tap \(GateQuestion.quoted(text))\(place)?",
            detail: "Claude wants to tap this control on your iPhone."
                + (grant == nil ? "" : " Allow for Now covers deleting\(place) for one hour."),
            grant: grant)
    }

    // MARK: - Sending a message

    /// Top-left corner that holds a back button, as fractions of the window.
    static let backCorner = CGSize(width: 0.25, height: 0.16)

    /// How far from a text's center a tap is still on the text, in points.
    static let onTextReach = 14.0

    /// How far above or below the control the message text is looked for, as a
    /// fraction of the window.
    static let messageReach = 0.25

    /// The top part of the window that names the person or subject.
    static let headerFraction = 0.25

    /// The refusal for a tap at `point` that may send a message: in a message
    /// app, on a control that shows no text, outside the back button's corner.
    static func sendRefusal(
        at point: CGPoint, elements: [TapPoint], windowSize: CGSize, front: FrontApp
    ) -> String? {
        guard let app = front.name, PermissionPolicy.isMessageApp(app) else { return nil }
        let inBackCorner = point.x < windowSize.width * backCorner.width
            && point.y < windowSize.height * backCorner.height
        if inBackCorner { return nil }
        let onText = elements.contains {
            $0.text != CoreMLElementDetector.iconLabel
                && abs($0.tapY - Double(point.y)) <= onTextReach && NeverTapGuard.horizontalGap(point, $0) == 0
        }
        return onText ? nil : sendText(app: app)
    }

    /// What a possible send says when it cannot be asked.
    static func sendText(app: String) -> String {
        "In \(app), this may send a message, and only the owner allows that. No input was sent. "
            + "Show him the message and who it goes to, and ask him to send it."
    }

    /// The question for a possible send: who is at the top of the screen, and
    /// the text around the control (or all of it, for Return).
    static func sendQuestion(
        app: String, at point: CGPoint?, elements: [TapPoint], windowHeight: Double, typed: String? = nil
    ) -> GateQuestion {
        let texts = elements.filter { $0.text != CoreMLElementDetector.iconLabel }
            .sorted { ($0.tapY, $0.tapX) < ($1.tapY, $1.tapX) }
        let headerEnd = windowHeight * headerFraction
        let header = texts.filter { $0.tapY <= headerEnd && !LandmarkPicker.isTimePattern($0.text) }
        let body = texts.filter { text in
            guard text.tapY > headerEnd else { return false }
            guard let point, Double(point.y) > headerEnd else { return true }
            return abs(text.tapY - Double(point.y)) <= windowHeight * messageReach
        }
        let line: ([TapPoint]) -> String = { GateQuestion.quoted($0.map(\.text).joined(separator: " ")) }
        return GateQuestion(
            title: "Send in \(app)?",
            detail: "This may send a message."
                + (typed.map { "\nClaude types: \(GateQuestion.quoted($0))" } ?? "") + "\nTop of the screen: \(line(header))\nNear the button: \(line(body))")
    }

    // MARK: - Look-only apps

    /// The question for input `LookOnlyGuard` refuses, with `front` in front.
    static func lookOnlyQuestion(tool: String, front: FrontApp) -> GateQuestion {
        guard let app = front.name else {
            return GateQuestion(
                title: "Let Claude use this screen?",
                detail: "Pocket can't tell which app is open on your iPhone. Claude wants to send one "
                    + "input there (\(tool)). Check the phone's window first.")
        }
        return GateQuestion(
            title: "Let Claude tap in \(app)?",
            detail: "\(app) is look-only. Allow lets Claude tap, type and swipe there for the rest of this "
                + "session. Paying, sending and deleting still ask.",
            grant: .init(scope: "input:" + AppNameKey.key(app), seconds: OwnerGate.sessionSeconds, byDefault: true))
    }
}
