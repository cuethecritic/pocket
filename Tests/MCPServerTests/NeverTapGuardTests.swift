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
// ABOUTME: Tests Pocket's never-tap and ask-first words (B2, B3): every kind of tap on such a control is refused before input.
// ABOUTME: Drives the real tap, long_press, double_tap, touch and run_steps handlers over stub screens, and the pure matcher.

import CoreGraphics
import XCTest
import HelperLib
@testable import mirroir_mcp

final class NeverTapGuardTests: XCTestCase {

    private func el(_ text: String, _ x: Double, _ y: Double, width: Double? = nil) -> TapPoint {
        TapPoint(text: text, tapX: x, tapY: y, confidence: 0.9, width: width)
    }

    private let policy = PermissionPolicy(skipPermissions: true, config: nil)

    // MARK: - Matching

    func testEveryDefaultWordMatchesAsAWholeWordInAnyCase() {
        let words = PermissionPolicy.defaultNeverTapWords
        for label in ["Delete Account", "REMOVE", "Erase All Content", "Pay $40.00", "Send Money",
                      "Transfer", "Confirm Purchase", "Buy Now", "Subscribe", "Sign Out"] {
            XCTAssertNotNil(NeverTapGuard.matchedWord(in: label, words: words), label)
        }
    }

    /// A word inside another word is a different control: Display is no Pay.
    func testAWordInsideAnotherWordDoesNotMatch() {
        let words = PermissionPolicy.defaultNeverTapWords
        for label in ["Display & Brightness", "PayPal", "Removed", "Buyer", "Deleted Items", "Signature"] {
            XCTAssertNil(NeverTapGuard.matchedWord(in: label, words: words), label)
        }
    }

    func testSkipElementsAddWordsAndRegexesButNeverRemoveTheDefaults() {
        let config = PermissionConfig(skipElements: ["cancel load", "/^reject/"])
        let words = PermissionPolicy(skipPermissions: false, config: config).neverTapWords
        XCTAssertEqual(Array(words.prefix(PermissionPolicy.defaultNeverTapWords.count)),
                       PermissionPolicy.defaultNeverTapWords)
        XCTAssertNotNil(NeverTapGuard.matchedWord(in: "Cancel Load", words: words))
        XCTAssertNotNil(NeverTapGuard.matchedWord(in: "Reject offer", words: words))
        XCTAssertNotNil(NeverTapGuard.matchedWord(in: "Delete", words: words))
    }

    func testAnEmptySkipElementsListLeavesTheDefaults() {
        let words = PermissionPolicy(skipPermissions: false, config: PermissionConfig(skipElements: [])).neverTapWords
        XCTAssertEqual(words, PermissionPolicy.defaultNeverTapWords)
    }

    // MARK: - Where a tap lands

    func testATapOnTheWordOrBesideItIsRefused() {
        let screen = [el("Delete Account", 200, 600, width: 120), el("Edit Profile", 200, 500, width: 90)]
        for point in [CGPoint(x: 200, y: 600), CGPoint(x: 140, y: 590), CGPoint(x: 270, y: 615)] {
            XCTAssertNotNil(NeverTapGuard.refusal(at: point, elements: screen, neverTap: policy.neverTapWords,
                                                  askFirst: [], app: nil), "\(point)")
        }
        XCTAssertNil(NeverTapGuard.refusal(at: CGPoint(x: 200, y: 500), elements: screen,
                                           neverTap: policy.neverTapWords, askFirst: [], app: nil))
    }

    // MARK: - Every kind of tap, through the real handlers

    private var input = StubInput()

    private func server(_ elements: [TapPoint]?) -> MCPServer {
        input = StubInput()
        let describer = StubDescriber()
        describer.describeResult = elements.map { ScreenDescriber.DescribeResult(elements: $0, screenshotBase64: "") }
        let registry = makeTestRegistry(bridge: StubBridge(), input: input, describer: describer)
        let server = MCPServer(policy: policy, transport: .stdio)
        MirroirMCP.registerRunStepsTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerInputTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerTapTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerTouchTools(server: server, registry: registry, policy: policy)
        return server
    }

    private func call(_ server: MCPServer, _ tool: String,
                      _ args: [String: JSONValue]) -> (text: String, isError: Bool) {
        let request = JSONRPCRequest(
            jsonrpc: "2.0", id: .number(1), method: "tools/call",
            params: .object(["name": .string(tool), "arguments": .object(args)]))
        guard let response = server.handleRequest(request),
              case .object(let result) = response.result,
              case .array(let content) = result["content"],
              case .object(let first) = content.first,
              case .string(let text) = first["text"] else { return ("", false) }
        if case .bool(let isError) = result["isError"] { return (text, isError) }
        return (text, false)
    }

    private let payScreen = [TapPoint(text: "Pay $40.00", tapX: 200, tapY: 700, confidence: 0.9, width: 90)]

    func testTapLongPressDoubleTapAndTouchOnANeverTapWordAreRefused() {
        let point: [String: JSONValue] = ["x": .number(200), "y": .number(700)]
        for tool in ["tap", "long_press", "double_tap"] {
            let result = call(server(payScreen), tool, point)
            XCTAssertTrue(result.isError, tool)
            XCTAssertTrue(result.text.contains("never-tap"), "\(tool): \(result.text)")
            XCTAssertTrue(input.tapCalls.isEmpty, tool)
        }
        let touch = call(server(payScreen), "touch",
                         ["action": .string("begin"), "x": .number(200), "y": .number(700)])
        XCTAssertTrue(touch.isError, touch.text)
        XCTAssertTrue(input.touchCalls.isEmpty)
    }

    func testTapByTextAndARunStepsTapOnANeverTapWordAreRefused() {
        let byText = call(server(payScreen), "tap", ["text": .string("Pay $40.00")])
        XCTAssertTrue(byText.isError, byText.text)
        XCTAssertTrue(byText.text.contains("never-tap"), byText.text)
        XCTAssertTrue(input.tapCalls.isEmpty)

        let steps = call(server(payScreen), "run_steps", ["steps": .array([.string("tap: Pay $40.00")])])
        XCTAssertTrue(steps.isError, steps.text)
        XCTAssertTrue(steps.text.contains("never-tap"), steps.text)
        XCTAssertTrue(input.tapCalls.isEmpty)
    }

    /// A label a step names is checked even when the screen does not show it.
    func testANeverTapLabelIsRefusedBeforeTheScreenIsSearched() {
        let steps = call(server([]), "run_steps", ["steps": .array([.string("tap: Sign Out")])])
        XCTAssertTrue(steps.isError, steps.text)
        XCTAssertTrue(steps.text.contains("never-tap"), steps.text)
    }

    /// A tap whose screen cannot be read clears nothing.
    func testATapOnAnUnreadableScreenIsRefused() {
        let result = call(server(nil), "tap", ["x": .number(10), "y": .number(10)])
        XCTAssertTrue(result.isError)
        XCTAssertTrue(result.text.contains("could not be read"), result.text)
        XCTAssertTrue(input.tapCalls.isEmpty)
    }

    func testAnOrdinaryTapStillGoesThrough() {
        let result = call(server([TapPoint(text: "Duty Status", tapX: 200, tapY: 300, confidence: 0.9)]),
                          "tap", ["x": .number(200), "y": .number(300)])
        XCTAssertFalse(result.isError, result.text)
        XCTAssertEqual(input.tapCalls.count, 1)
    }

    // MARK: - Ask-first words (Motive certify and dispatcher messages)

    func testMotivesCertifyAndSendWaitForTheOwnerWhileMotiveIsInFront() {
        let screen = [el("Certify", 200, 700, width: 60), el("Send", 300, 800, width: 40), el("Log", 100, 100)]
        let words = FrontApp.app("Motive").askFirstWords(policy)
        for point in [CGPoint(x: 200, y: 700), CGPoint(x: 300, y: 800)] {
            let refusal = NeverTapGuard.refusal(at: point, elements: screen, neverTap: policy.neverTapWords,
                                                askFirst: words, app: "Motive")
            XCTAssertTrue(refusal?.contains("only the owner taps") == true, refusal ?? "nil")
        }
        XCTAssertNil(NeverTapGuard.refusal(at: CGPoint(x: 100, y: 100), elements: screen,
                                           neverTap: policy.neverTapWords, askFirst: words, app: "Motive"))
    }

    func testAnotherKnownAppHasNoAskFirstWordsButAnUnknownAppHasThemAll() {
        XCTAssertEqual(FrontApp.app("Maps").askFirstWords(policy), [])
        XCTAssertEqual(Set(FrontApp.unknown.askFirstWords(policy)), ["certify", "agree", "send", "sign"])
        let extra = PermissionPolicy(skipPermissions: false,
                                     config: PermissionConfig(askFirst: ["motive": ["submit"]]))
        XCTAssertEqual(FrontApp.app("Motive").askFirstWords(extra), ["certify", "agree", "send", "sign", "submit"])
    }

    // MARK: - Found by the attack pass (22 Dec 2026)

    /// iOS buttons and rows reach far past their text: a tap at the edge of a
    /// full-width "Sign Out" lands on it. Side-by-side buttons keep their halves.
    func testATapOnAButtonsPaddingIsRefusedButItsNeighbourIsNot() {
        let signOut = [el("Sign Out", 207, 600, width: 60)]
        XCTAssertNotNil(NeverTapGuard.refusal(at: CGPoint(x: 30, y: 605), elements: signOut,
                                              neverTap: policy.neverTapWords, askFirst: [], app: nil))
        let sheet = [el("Cancel", 100, 700, width: 50), el("Delete", 300, 700, width: 50)]
        XCTAssertNil(NeverTapGuard.refusal(at: CGPoint(x: 60, y: 700), elements: sheet,
                                           neverTap: policy.neverTapWords, askFirst: [], app: nil))
        XCTAssertNotNil(NeverTapGuard.refusal(at: CGPoint(x: 360, y: 700), elements: sheet,
                                              neverTap: policy.neverTapWords, askFirst: [], app: nil))
    }

    /// A swipe or drag that starts on a control touches it first: a zero-length
    /// one is a tap, and a sideways one on a row can fire its full-swipe action.
    func testASwipeOrDragStartingOnANeverTapWordIsRefused() {
        let stroke: [String: JSONValue] = ["from_x": .number(200), "from_y": .number(700),
                                           "to_x": .number(200), "to_y": .number(700)]
        for tool in ["swipe", "drag"] {
            let result = call(server(payScreen), tool, stroke)
            XCTAssertTrue(result.isError, tool)
            XCTAssertTrue(result.text.contains("never-tap"), "\(tool): \(result.text)")
            XCTAssertTrue(input.swipeCalls.isEmpty && input.dragCalls.isEmpty, tool)
        }
    }

    func testHyphenatedAndOtherWordsForTheSameActionsMatch() {
        for label in ["Sign-out", "Log Out", "Logout", "Checkout", "Withdraw"] {
            XCTAssertNotNil(NeverTapGuard.matchedWord(in: label, words: policy.neverTapWords), label)
        }
    }

    /// launch_app opens Spotlight's top hit, so a near-miss name still opens Motive.
    func testANearMissNameKeepsMotivesAskFirstWords() {
        for name in ["Motive.", "motive ", "Motiv", "MOTIVE"] {
            XCTAssertEqual(FrontApp.app(name).askFirstWords(policy), ["certify", "agree", "send", "sign"], name)
        }
    }
}
