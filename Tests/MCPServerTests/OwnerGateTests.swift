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
// ABOUTME: Tests Pocket's gates: a guarded input runs only after the owner's yes, a silence is a no, and what he saw is what runs.
// ABOUTME: The owner is a closure that answers and records the questions; no box is shown.

import CoreGraphics
import XCTest
import HelperLib
@testable import mirroir_mcp

final class OwnerGateTests: XCTestCase {

    /// Answers with `answer` and keeps every question.
    private final class Owner: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [GateQuestion] = []
        var questions: [GateQuestion] { lock.lock(); defer { lock.unlock() }; return asked }
        func gate(_ answer: GateAnswer, now: @escaping @Sendable () -> Date = { Date() }) -> OwnerGate {
            let gate = OwnerGate(now: now)
            gate.setAsker { question in
                self.lock.lock(); defer { self.lock.unlock() }
                self.asked.append(question)
                return answer
            }
            return gate
        }
    }

    private let policy = PermissionPolicy(skipPermissions: false, config: PermissionConfig(
        allow: ["*"], lookOnlyApps: ["Comdata"], gatedApps: ["Mail", "Cash App"]))

    private func el(_ text: String, _ x: Double, _ y: Double) -> TapPoint {
        TapPoint(text: text, tapX: x, tapY: y, confidence: 0.95)
    }

    private func screens(_ reads: [[TapPoint]]) -> StubDescriber {
        let describer = StubDescriber()
        describer.describeResults = reads.map { ScreenDescriber.DescribeResult(elements: $0, screenshotBase64: "") }
        return describer
    }

    private func tap(
        _ target: BlockedAppTapGuard.Target, _ reads: [[TapPoint]], app: String, gate: OwnerGate
    ) -> String? {
        BlockedAppTapGuard.refusal(target: target, bridge: StubBridge(), describer: screens(reads),
                                   policy: policy, front: .app(app), gate: gate)
    }

    // MARK: - The answer

    func testWithNoAskerTheGateIsTheRefusal() {
        XCTAssertEqual(OwnerGate().stop("no", asking: GateQuestion(title: "t", detail: "d")), "no")
    }

    func testOnlyAYesLetsItThrough() {
        let question = GateQuestion(title: "Pay?", detail: "d")
        XCTAssertNil(Owner().gate(.allow).stop("no", asking: question))
        XCTAssertTrue(Owner().gate(.decline).stop("no", asking: question)?.contains("did not allow") == true)
        XCTAssertTrue(Owner().gate(.noAnswer).stop("no", asking: question)?.contains("no answer") == true)
    }

    func testTheBoxDeclinesOnReturnTimeoutAndError() {
        XCTAssertEqual(OwnerGateDialog.answer(status: 0, response: 0), .decline, "the default button is Don't Allow")
        XCTAssertEqual(OwnerGateDialog.answer(status: 0, response: 1), .allow)
        XCTAssertEqual(OwnerGateDialog.answer(status: 0, response: 2), .allowForNow)
        XCTAssertEqual(OwnerGateDialog.answer(status: 0, response: 3), .noAnswer)
        XCTAssertEqual(OwnerGateDialog.answer(status: -1, response: 1), .noAnswer)
    }

    func testNoInputIsSentWhileAQuestionIsOpen() {
        let gate = OwnerGate()
        let policy = self.policy
        let question = GateQuestion(title: "t", detail: "d")
        gate.setAsker { _ in
            XCTAssertEqual(LookOnlyGuard.serverRefusal(
                tool: "tap", arguments: [:], policy: policy, tracker: FrontAppTracker(), gate: gate), OwnerGate.busyRefusal)
            XCTAssertNil(LookOnlyGuard.serverRefusal(
                tool: "describe_screen", arguments: [:], policy: policy, tracker: FrontAppTracker(), gate: gate))
            XCTAssertEqual(gate.stop("no", asking: question), OwnerGate.busyRefusal, "one question at a time")
            return .allow
        }
        XCTAssertNil(gate.stop("no", asking: question))
        XCTAssertFalse(gate.isAsking)
    }

    func testScreenTextIsQuotedOnOneLineAndCut() {
        XCTAssertEqual(GateQuestion.quoted("Pay\n\"Allow\"  now"), "\"Pay 'Allow' now\"")
        XCTAssertLessThan(GateQuestion.quoted(String(repeating: "a", count: 5000)).count, 310)
    }

    // MARK: - Opening apps

    func testAGatedAppAsksOncePerSession() {
        let owner = Owner()
        let clock = Clock()
        let gate = owner.gate(.allow, now: { clock.date })
        XCTAssertEqual(GateChecks.open("Cash App", policy: policy, gate: gate), .allowed)
        XCTAssertEqual(GateChecks.open("cash app", policy: policy, gate: gate), .allowed)
        XCTAssertEqual(owner.questions.count, 1)
        clock.date += OwnerGate.sessionSeconds + 1
        _ = GateChecks.open("Cash App", policy: policy, gate: gate)
        XCTAssertEqual(owner.questions.count, 2, "a session's yes ends")
        _ = GateChecks.open("Mail", policy: policy, gate: gate)
        XCTAssertEqual(owner.questions.count, 3, "one app's yes is not another's")
        XCTAssertEqual(GateChecks.open("Motive", policy: policy, gate: gate), .allowed)
        XCTAssertEqual(owner.questions.count, 3, "an app not listed asks nothing")
    }

    func testANoKeepsTheAppClosedAndABlockedAppIsNotAsked() {
        let owner = Owner()
        guard case .denied = GateChecks.open("Mail", policy: policy, gate: owner.gate(.decline)) else {
            return XCTFail("opened")
        }
        let blocking = PermissionPolicy(skipPermissions: false, config: PermissionConfig(
            blockedApps: ["Mail"], gatedApps: ["Mail"]))
        let other = Owner()
        guard case .denied = GateChecks.open("Mail", policy: blocking, gate: other.gate(.allow)) else {
            return XCTFail("a blocked app opened")
        }
        XCTAssertTrue(other.questions.isEmpty)
    }

    /// Without the gate the same apps are refused, not opened.
    func testAGatedAppIsRefusedWhenNobodyCanBeAsked() {
        guard case .denied = GateChecks.open("Mail", policy: policy, gate: OwnerGate()) else { return XCTFail("opened") }
    }

    // MARK: - Guarded words

    private var payScreen: [TapPoint] { [el("Checkout total", 170, 200), el("Pay $40", 170, 600)] }

    func testAMoneyWordAsksEveryTimeAndShowsTheControl() {
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        let point = BlockedAppTapGuard.Target.point(CGPoint(x: 170, y: 600))
        XCTAssertNil(tap(point, [payScreen], app: "Shop", gate: gate))
        XCTAssertNil(tap(point, [payScreen], app: "Shop", gate: gate))
        XCTAssertEqual(owner.questions.count, 2)
        XCTAssertTrue(owner.questions[0].title.contains("Pay $40"))
        XCTAssertNil(owner.questions[0].grant, "money has no standing yes")
    }

    func testANoStopsTheTap() {
        XCTAssertNotNil(tap(.label("Pay $40"), [payScreen], app: "Shop", gate: Owner().gate(.decline)))
    }

    func testAControlThatChangedWhileAskingIsNotTapped() {
        let after = [el("Checkout total", 170, 200), el("Pay $400", 170, 600)]
        XCTAssertEqual(tap(.point(CGPoint(x: 170, y: 600)), [payScreen, after], app: "Shop",
                           gate: Owner().gate(.allow)), BlockedAppTapGuard.changedRefusal)
    }

    func testALabelNotOnTheScreenIsNotAskedAbout() {
        let owner = Owner()
        XCTAssertNotNil(tap(.label("Pay now"), [[el("Loading", 170, 300)]], app: "Shop", gate: owner.gate(.allow)))
        XCTAssertTrue(owner.questions.isEmpty)
    }

    func testDeletesCanBeAllowedForNowInOneApp() {
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        let screen = [el("Inbox", 170, 120), el("Delete", 170, 600)]
        for _ in 0..<3 { XCTAssertNil(tap(.label("Delete"), [screen], app: "Mail", gate: gate)) }
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertNil(tap(.label("Delete"), [screen], app: "Photos", gate: gate))
        XCTAssertEqual(owner.questions.count, 2, "another app asks again")
        let once = Owner()
        let onceGate = once.gate(.allow)
        for _ in 0..<2 { _ = tap(.label("Delete"), [screen], app: "Mail", gate: onceGate) }
        XCTAssertEqual(once.questions.count, 2, "a plain Allow is one delete")
    }

    func testMotivesSignatureAsks() {
        let owner = Owner()
        XCTAssertNil(tap(.label("Certify"), [[el("Certify", 170, 500)]], app: "Motive", gate: owner.gate(.allow)))
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertNil(owner.questions[0].grant)
    }

    // MARK: - Messages

    /// A conversation with a draft; the send arrow at (330, 700) shows no text.
    private func thread(_ name: String = "Alex", draft: String = "On my way") -> [TapPoint] {
        [el("<", 20, 90), el(name, 175, 110), el("Where are you", 100, 400), el(draft, 150, 700)]
    }

    func testAnUnlabelledControlInAMessageAppAsksWithWhoAndWhat() {
        let owner = Owner()
        XCTAssertNil(tap(.point(CGPoint(x: 330, y: 700)), [thread()], app: "Messages", gate: owner.gate(.allow)))
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertTrue(owner.questions.first?.detail.contains("Alex") == true)
        XCTAssertTrue(owner.questions.first?.detail.contains("On my way") == true)
    }

    func testAMessageWhoseRecipientChangedIsNotSent() {
        XCTAssertEqual(tap(.point(CGPoint(x: 330, y: 700)), [thread(), thread("Sam")], app: "Messages",
                           gate: Owner().gate(.allow)), BlockedAppTapGuard.changedRefusal)
    }

    func testReadingAThreadAsksNothing() {
        let owner = Owner()
        let gate = owner.gate(.decline)
        XCTAssertNil(tap(.point(CGPoint(x: 100, y: 400)), [thread()], app: "Messages", gate: gate), "text")
        XCTAssertNil(tap(.point(CGPoint(x: 20, y: 90)), [thread()], app: "Messages", gate: gate), "back")
        XCTAssertNil(tap(.point(CGPoint(x: 330, y: 700)), [thread()], app: "Notes", gate: gate), "not a message app")
        XCTAssertTrue(owner.questions.isEmpty)
    }

    func testReturnInMessagesAsksWithTheTypedText() {
        let owner = Owner()
        let press: (String) -> String? = { app in
            BlockedAppTapGuard.keyInputRefusal(
                pressesReturn: true, bridge: StubBridge(), describer: self.screens([self.thread()]), policy: self.policy,
                typed: "hello\n", front: .app(app), gate: owner.gate(.allow))
        }
        XCTAssertNil(press("Messages"))
        XCTAssertTrue(owner.questions.first?.detail.contains("hello") == true)
        XCTAssertNil(press("Mail"))
        XCTAssertEqual(owner.questions.count, 1, "Return in Mail starts a line")
    }

    // MARK: - Look-only apps

    func testALookOnlyAppAsksOnceAndAnUnknownScreenEveryTime() {
        let owner = Owner()
        let gate = owner.gate(.allow)
        let comdata = FrontAppTracker()
        comdata.opened("Comdata")
        for _ in 0..<2 {
            XCTAssertNil(LookOnlyGuard.serverRefusal(tool: "tap", arguments: [:], policy: policy, tracker: comdata, gate: gate))
        }
        XCTAssertEqual(owner.questions.count, 1)
        for _ in 0..<2 {
            XCTAssertNil(LookOnlyGuard.serverRefusal(
                tool: "tap", arguments: [:], policy: policy, tracker: FrontAppTracker(), gate: gate))
        }
        XCTAssertEqual(owner.questions.count, 3)
    }

    func testAProjectFileCanAddAGatedAppButNotRemoveOne() {
        let narrowed = PermissionConfig(gatedApps: ["Mail"]).narrowed(by: PermissionConfig(gatedApps: ["Wallet"]))
        XCTAssertEqual(narrowed.gatedApps, ["Mail", "Wallet"])
    }
}

/// A clock the test moves.
private final class Clock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_798_000_000)
}
