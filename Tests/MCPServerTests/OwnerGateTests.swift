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

    /// Found on Cue's Mac: input went through with no box seen. Only a named
    /// button, clicked at a person's pace, is a yes.
    func testOnlyANamedButtonIsAnAnswer() {
        func read(_ text: String, status: Int32 = 0, after seconds: TimeInterval = 5) -> GateAnswer {
            OwnerGateDialog.answer(.exited(status: status, stdout: Data(text.utf8), stderr: Data()), after: seconds)
        }
        XCTAssertEqual(read("Don't Allow|false\n"), .decline)
        XCTAssertEqual(read("Allow|false\n"), .allow)
        XCTAssertEqual(read("Allow for Now|false\n"), .allowForNow)
        for text in ["", "|true", "Allow|true", "Allow", "1", "0", "Allow|false extra"] {
            XCTAssertEqual(read(text), .noAnswer, text)
        }
        XCTAssertEqual(read("Allow|false", status: 1), .noAnswer)
        XCTAssertEqual(read("Allow|false", after: 0.1), .noAnswer, "too quick to be read")
        XCTAssertEqual(read("Allow for Now|false", after: 0.1), .noAnswer)
        XCTAssertEqual(OwnerGateDialog.answer(.timedOut, after: 50), .noAnswer)
        XCTAssertEqual(OwnerGateDialog.answer(.cannotStart("x"), after: 5), .noAnswer)
    }

    /// The real box, with nobody there to click it.
    func testTheRealBoxWaitsAndThenIsNoAnswer() {
        let grant = GateQuestion.Grant(scope: "s", seconds: 1, byDefault: false)
        for question in [GateQuestion(title: "Test \"quoted\"?", detail: "It's a test.\nSecond line"),
                         GateQuestion(title: "Test?", detail: "three buttons", grant: grant)] {
            let start = Date()
            XCTAssertEqual(OwnerGateDialog.ask(question, waiting: 3), .noAnswer)
            XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(start), 2.5, "the box was up")
        }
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
        XCTAssertTrue(owner.questions[0].detail.contains("Pay $40"))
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

    /// A conversation with a draft; the send arrow at (`arrow`) shows no text.
    /// Positions are fractions of the stub window.
    private var size: CGSize { StubBridge().windowInfo?.size ?? .zero }
    private var arrow: CGPoint { CGPoint(x: size.width * 0.95, y: size.height * 0.8) }
    private func thread(_ name: String = "Alex", draft: String = "On my way") -> [TapPoint] {
        let w = Double(size.width), h = Double(size.height)
        return [el("<", w * 0.05, h * 0.12), el(name, w * 0.5, h * 0.14), el("Where are you", w * 0.3, h * 0.45),
                el(draft, w * 0.35, h * 0.8)]
    }

    func testAnUnlabelledControlInAMessageAppAsksWithWhoAndWhat() {
        let owner = Owner()
        XCTAssertNil(tap(.point(arrow), [thread()], app: "Messages", gate: owner.gate(.allow)))
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertTrue(owner.questions.first?.detail.contains("Alex") == true)
        XCTAssertTrue(owner.questions.first?.detail.contains("On my way") == true)
    }

    func testAMessageWhoseRecipientChangedIsNotSent() {
        XCTAssertEqual(tap(.point(arrow), [thread(), thread("Sam")], app: "Messages",
                           gate: Owner().gate(.allow)), BlockedAppTapGuard.changedRefusal)
    }

    func testReadingAThreadAsksNothing() {
        let owner = Owner()
        let gate = owner.gate(.decline)
        XCTAssertNil(tap(.point(CGPoint(x: size.width * 0.3, y: size.height * 0.45)), [thread()], app: "Messages", gate: gate), "text")
        XCTAssertNil(tap(.point(CGPoint(x: size.width * 0.05, y: size.height * 0.12)), [thread()], app: "Messages", gate: gate), "back")
        XCTAssertNil(tap(.point(arrow), [thread()], app: "Notes", gate: gate), "not a message app")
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

    /// Attack pass: a draft that says "remove" must not ride on a delete's yes.
    func testADeleteYesNeverCoversASend() {
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        XCTAssertNil(tap(.label("Delete"), [[el("Delete", 170, 600)]], app: "Messages", gate: gate))
        XCTAssertNil(tap(.point(arrow), [thread(draft: "please remove me")], app: "Messages", gate: gate))
        XCTAssertEqual(owner.questions.count, 2)
        XCTAssertTrue(owner.questions.last?.title.contains("Send in Messages") == true)
        XCTAssertNil(owner.questions.last?.grant)
    }

    func testADeleteBesideMoneyOrOfAnAccountHasNoStandingYes() {
        XCTAssertNil(GateChecks.wordQuestion(texts: ["Remove", "Pay"], words: ["remove", "pay"], app: "Shop").grant)
        XCTAssertNil(GateChecks.wordQuestion(texts: ["Delete Account"], words: ["delete"], app: "Shop").grant)
        XCTAssertNotNil(GateChecks.wordQuestion(texts: ["Delete"], words: ["delete"], app: "Shop").grant)
    }

    func testAButtonThatReadsSendAsksInMail() {
        let owner = Owner()
        XCTAssertNil(tap(.label("Send"), [[el("New Message", 100, 120), el("Send", 300, 120)]], app: "Mail",
                         gate: owner.gate(.allow)))
        XCTAssertEqual(owner.questions.count, 1)
    }

    /// Deleting asks, and "Allow for Now" keeps an inbox cleanup to one box.
    func testMailsBinAsksOnceForNowAndASendStillAsks() {
        let w = Double(size.width), h = Double(size.height)
        let bin = CGPoint(x: size.width * 0.5, y: size.height * 0.95)
        let reading = [el("Inbox", w * 0.2, h * 0.12), el("Your order", w * 0.4, h * 0.4)]
        let writing = [el("Cancel", w * 0.15, h * 0.12), el("Subject: Hi", w * 0.3, h * 0.35)]
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        XCTAssertNil(tap(.point(CGPoint(x: w * 0.4, y: h * 0.4)), [reading], app: "Mail", gate: gate))
        XCTAssertTrue(owner.questions.isEmpty, "opening a mail")
        XCTAssertNil(tap(.point(bin), [reading], app: "Mail", gate: gate))
        XCTAssertNil(tap(.point(bin), [reading], app: "Mail", gate: gate))
        XCTAssertNil(tap(.label("Trash"), [[el("Trash", w * 0.5, h * 0.6)]], app: "Mail", gate: gate))
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertNil(tap(.point(bin), [writing], app: "Mail", gate: gate))
        XCTAssertEqual(owner.questions.count, 2)
        XCTAssertTrue(owner.questions.last?.title.contains("Send in Mail") == true)
    }

    // MARK: - Second attack pass

    func testAStrokeThatEndsWhereItStartsIsATap() {
        for end in [arrow, CGPoint(x: arrow.x - 20, y: arrow.y)] {
            let refused = BlockedAppTapGuard.refusal(
                target: .point(arrow), bridge: StubBridge(), describer: screens([thread()]), policy: policy,
                front: .app("Messages"), gate: Owner().gate(.decline), stroke: BlockedAppTapGuard.Stroke(to: end))
            XCTAssertTrue(refused?.contains("Send in Messages") == true)
        }
    }

    func testAShareSheetOverAnotherAppAsksBeforeItSends() {
        let owner = Owner()
        let sheet = [el("New Message", size.width * 0.5, size.height * 0.1), el("To: Alex", size.width * 0.2, size.height * 0.16)]
        XCTAssertNotNil(tap(.point(arrow), [sheet], app: "Photos", gate: owner.gate(.decline)))
        XCTAssertNil(tap(.point(arrow), [[el("Library", 100, 100)]], app: "Photos", gate: owner.gate(.decline)))
        XCTAssertEqual(owner.questions.count, 1)
    }

    func testAnArrowReadAsOneLetterStillAsks() {
        let read = thread() + [el("T", Double(arrow.x), Double(arrow.y))]
        XCTAssertNotNil(tap(.point(arrow), [read], app: "Messages", gate: Owner().gate(.decline)))
    }

    func testAMisspelledMailAppAndAQuickReplyAreChecked() {
        let read = [el("Hello there", size.width * 0.3, size.height * 0.4)]
        let top = CGPoint(x: size.width * 0.9, y: size.height * 0.1)
        let low = CGPoint(x: size.width * 0.9, y: size.height * 0.7)
        for (app, point) in [("Gmai", top), ("Gmai", low), ("Gmail", low), ("Outlook", low)] {
            let owner = Owner()
            XCTAssertNotNil(tap(.point(point), [read], app: app, gate: owner.gate(.decline)), app)
            XCTAssertTrue(owner.questions.first?.title.contains("Send in") == true, app)
        }
    }

    func testMapsIsNotAMessageApp() {
        XCTAssertFalse(PermissionPolicy.isMessageApp("Maps"))
        XCTAssertTrue(PermissionPolicy.isMessageApp("Mial"))
    }

    func testRepeatedAndHeldSidewaysMovesWaitInAMessageApp() {
        XCTAssertNotNil(GateChecks.scrollRefusal(.left, front: .app("Mail")))
        XCTAssertNil(GateChecks.scrollRefusal(.down, front: .app("Mail")))
        XCTAssertNil(GateChecks.scrollRefusal(.left, front: .app("Photos")))
        XCTAssertNotNil(GateChecks.heldMoveRefusal(front: .app("Mail")))
        XCTAssertNil(GateChecks.heldMoveRefusal(front: .app("Photos")))
    }

    func testAHeldFingerCanAlwaysBeLifted() {
        for (action, lifts) in [("end", true), ("cancel", true), ("begin", false), ("move", false)] {
            let refused = LookOnlyGuard.serverRefusal(
                tool: "touch", arguments: ["action": .string(action)], policy: policy, tracker: FrontAppTracker(),
                gate: Owner().gate(.allow))
            XCTAssertEqual(refused == nil, lifts, action)
        }
    }

    func testAFullSwipeOverAMailAsksAndAScrollDoesNot() {
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        let start = CGPoint(x: size.width * 0.9, y: size.height * 0.45)
        let stroke: (CGPoint) -> String? = { end in
            BlockedAppTapGuard.refusal(
                target: .point(start), bridge: StubBridge(), describer: self.screens([self.thread()]), policy: self.policy,
                front: .app("Mail"), gate: gate, stroke: BlockedAppTapGuard.Stroke(to: end))
        }
        XCTAssertNil(stroke(CGPoint(x: start.x, y: size.height * 0.1)))
        XCTAssertTrue(owner.questions.isEmpty, "a scroll")
        XCTAssertNil(stroke(CGPoint(x: size.width * 0.1, y: start.y)))
        XCTAssertNil(stroke(CGPoint(x: size.width * 0.1, y: start.y)))
        XCTAssertEqual(owner.questions.count, 1, "allowed for now")
    }

    func testAnUnfamiliarCommandShortcutAsksInMail() {
        XCTAssertTrue(GateChecks.maySendChord(["command", "return"]))
        XCTAssertTrue(GateChecks.maySendChord(["command", "shift", "d"]))
        XCTAssertFalse(GateChecks.maySendChord(["command", "a"]))
        XCTAssertFalse(GateChecks.maySendChord(["return"]))
    }

    /// Attack pass: in a long thread the draft is the last text, so the cut takes the start.
    func testTheDraftIsShownUnderALongThread() {
        let w = Double(size.width), h = Double(size.height)
        let long = (0..<20).map { el("a long earlier message number \($0)", w * 0.4, h * (0.35 + Double($0) * 0.02)) }
        let question = GateChecks.sendQuestion(
            app: "Messages", at: nil, elements: long + [el("the draft", w * 0.4, h * 0.85)], windowHeight: h)
        XCTAssertTrue(question.detail.contains("the draft"))
    }

    /// On Cue's phone the Finance folder asked, one letter from Binance.
    func testAFolderAsksNothingAndTheAppInsideDoes() {
        let policy = PermissionPolicy(skipPermissions: false, config: PermissionConfig(
            allow: ["*"], gatedApps: ["Binance"]))
        let height = Double(size.height)
        let home = [el("Finance", 59, 255), el("Binance", 174, 255), el("Q Search", 176, height * 0.82)]
        let owner = Owner()
        let gate = owner.gate(.allow)
        let open: (Double) -> String? = { x in
            BlockedAppTapGuard.refusal(at: CGPoint(x: x, y: 250), elements: home, windowHeight: height,
                                       policy: policy, gate: gate)
        }
        XCTAssertNil(open(59))
        XCTAssertTrue(owner.questions.isEmpty)
        XCTAssertNil(open(174))
        XCTAssertEqual(owner.questions.count, 1)
    }

    func testShortNamesDoNotGateOtherApps() {
        let policy = PermissionPolicy(skipPermissions: false, config: PermissionConfig(
            allow: ["*"], gatedApps: ["Chime", "Dave", "Self", "Zip", "IRS", "Found", "Binance US", "Mail"]))
        for app in ["Chrome", "Waze", "Yelp", "Zipcar", "First Watch", "Food", "Weather"] {
            XCTAssertFalse(policy.isGated(app), app)
        }
        for app in ["chime", "Dave", "Zip", "IRS", "Binance....", "Mai1", "Hotmail"] {
            XCTAssertTrue(policy.isGated(app), app)
        }
    }

    // MARK: - Motive, as read on Cue's phone

    func testMotivesSignLogAsksEveryTimeAndTheAppsRealNameCounts() {
        let sign = [el("WED | DEC 23", 174, 103), el("I hereby certify that my data entries", 175, 188), el("Sign Log", 175, 266)]
        let owner = Owner()
        let gate = owner.gate(.allowForNow)
        for app in ["Motive", "Motive Driver"] {
            XCTAssertNil(tap(.label("Sign Log"), [sign], app: app, gate: gate))
            XCTAssertNil(tap(.point(CGPoint(x: 175, y: 266)), [sign], app: app, gate: gate))
        }
        XCTAssertEqual(owner.questions.count, 4)
        XCTAssertNil(owner.questions.last?.grant, "no standing yes for a signature")
    }

    func testMotivesChatAsksToSendAndTheLogDoesNot() {
        let w = Double(size.width), h = Double(size.height)
        let send = CGPoint(x: w * 0.92, y: h * 0.93)
        let chat = [el("Rheiane Grenell", w * 0.5, h * 0.13), el("Is the Fresno unit ready", w * 0.4, h * 0.93)]
        let day = [el("Log", w * 0.14, h * 0.19), el("Form", w * 0.38, h * 0.19), el("Sign", w * 0.62, h * 0.19),
                   el("Inspection", w * 0.86, h * 0.19), el("Off Duty", w * 0.18, h * 0.4)]
        let owner = Owner()
        let gate = owner.gate(.decline)
        XCTAssertNil(tap(.point(send), [day], app: "Motive Driver", gate: gate), "the + that adds an entry")
        XCTAssertNil(tap(.point(CGPoint(x: w * 0.18, y: h * 0.4)), [day], app: "Motive Driver", gate: gate))
        XCTAssertTrue(owner.questions.isEmpty)
        XCTAssertNotNil(tap(.point(send), [chat], app: "Motive Driver", gate: gate))
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertTrue(owner.questions.first?.title.contains("Send in Motive") == true)
        XCTAssertTrue(PermissionPolicy.returnMaySend("Motive Driver"))
    }

    // MARK: - Look-only apps

    func testALookOnlyAppAsksOnceAndAnUnknownScreenIsRefused() {
        let owner = Owner()
        let gate = owner.gate(.allow)
        let comdata = FrontAppTracker()
        comdata.opened("Comdata")
        for _ in 0..<2 {
            XCTAssertNil(LookOnlyGuard.serverRefusal(tool: "tap", arguments: [:], policy: policy, tracker: comdata, gate: gate))
        }
        XCTAssertEqual(owner.questions.count, 1)
        XCTAssertTrue(LookOnlyGuard.serverRefusal(
            tool: "tap", arguments: [:], policy: policy, tracker: FrontAppTracker(), gate: gate)?
            .contains("launch_app") == true, "an unknown screen is not asked about")
        XCTAssertEqual(owner.questions.count, 1)
    }

    /// Attack pass: a gated app may be on an unknown screen too.
    func testAGatedAppMakesAnUnknownScreenWait() {
        let gated = PermissionPolicy(skipPermissions: false, config: PermissionConfig(allow: ["*"], gatedApps: ["Mail"]))
        XCTAssertNotNil(LookOnlyGuard.serverRefusal(
            tool: "type_text", arguments: [:], policy: gated, tracker: FrontAppTracker(), gate: Owner().gate(.allow)))
    }

    /// Attack pass: a deep link opens an app nobody was asked about.
    func testADeepLinkIsRefusedWhileAppsAreGated() {
        guard case .denied = policy.checkURLOpen("sms:5551234") else { return XCTFail("opened") }
        XCTAssertEqual(policy.checkURLOpen("https://example.com"), .allowed)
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
