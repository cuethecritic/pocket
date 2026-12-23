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
// ABOUTME: Tests Pocket B4: no typing, key press or keypad tap on a passcode, password or code prompt, nor on an unreadable screen.
// ABOUTME: Screens are text as OCR reads each prompt; the handlers are the real type_text, press_key, hold_keys, tap and run_steps.

import XCTest
import HelperLib
@testable import mirroir_mcp

final class SecretScreenGuardTests: XCTestCase {

    private func el(_ text: String, _ x: Double = 200, _ y: Double = 300) -> TapPoint {
        TapPoint(text: text, tapX: x, tapY: y, confidence: 0.9)
    }

    /// The phone's passcode prompt: its title and the letters under the digits.
    private var passcodeKeypad: [TapPoint] {
        let keys: [String] = ["1", "2", "ABC", "3", "DEF", "4", "GHI", "5", "JKL", "6", "MNO",
                              "7", "PQRS", "8", "TUV", "9", "WXYZ", "0", "Emergency", "Cancel"]
        var screen: [TapPoint] = [el("Enter iPhone Passcode", 200, 160)]
        for (offset, key) in keys.enumerated() {
            screen.append(el(key, Double(80 + (offset % 3) * 120), Double(300 + offset * 20)))
        }
        return screen
    }

    /// Each prompt as OCR reads it: Apple Account, App Store, a bank PIN, a sign-in code.
    private var prompts: [[TapPoint]] {
        [[el("Sign in to the iTunes Store"), el("Enter the password for your Apple Account")],
         [el("Apple ID Password"), el("Cancel"), el("Sign In")],
         [el("Use Face ID or enter your PIN"), el("Forgot PIN?")],
         [el("Enter the verification code sent to your phone")],
         [el("Password"), el("Log In")]]
    }

    func testEveryPromptIsToldAsASecretScreen() {
        XCTAssertTrue(SecretScreenGuard.showsSecretEntry(passcodeKeypad))
        XCTAssertTrue(SecretScreenGuard.showsPasscodeKeypad(passcodeKeypad))
        for screen in prompts {
            XCTAssertTrue(SecretScreenGuard.showsSecretEntry(screen), "\(screen.map(\.text))")
        }
    }

    func testAnOrdinaryScreenIsNoSecretScreen() {
        let motive = [el("Hours of Service"), el("On Duty"), el("Driving"), el("Add Remark"), el("8:00 AM")]
        XCTAssertFalse(SecretScreenGuard.showsSecretEntry(motive))
    }

    /// A dialer's keypad asks for nothing, so its digits may be tapped.
    func testADialerKeypadIsNoPasscodeKeypad() {
        let dialer = passcodeKeypad.filter { $0.text != "Enter iPhone Passcode" }
        XCTAssertTrue(SecretScreenGuard.showsKeypad(dialer))
        XCTAssertFalse(SecretScreenGuard.showsPasscodeKeypad(dialer))
    }

    // MARK: - Through the real handlers

    private var input = StubInput()

    private func server(_ elements: [TapPoint]?) -> MCPServer {
        input = StubInput()
        let describer = StubDescriber()
        describer.describeResult = elements.map { ScreenDescriber.DescribeResult(elements: $0, screenshotBase64: "") }
        let policy = PermissionPolicy(skipPermissions: true, config: nil)
        let registry = makeTestRegistry(bridge: StubBridge(), input: input, describer: describer)
        let server = MCPServer(policy: policy, transport: .stdio)
        MirroirMCP.registerRunStepsTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerInputTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerTapTools(server: server, registry: registry, policy: policy)
        MirroirMCP.registerHoldKeysTools(server: server, registry: registry, policy: policy)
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

    func testTypingAndKeysAreRefusedOnEveryPrompt() {
        for screen in prompts + [passcodeKeypad] {
            let typed = call(server(screen), "type_text", ["text": .string("123456")])
            XCTAssertTrue(typed.isError, typed.text)
            XCTAssertTrue(typed.text.contains("passcode, password or code prompt"), typed.text)
            XCTAssertTrue(input.typeCalls.isEmpty)

            let key = call(server(screen), "press_key", ["key": .string("1")])
            XCTAssertTrue(key.isError, key.text)
            XCTAssertFalse(input.keyboardLog.contains { $0.hasPrefix("key:") })

            let held = call(server(screen), "hold_keys", ["keys": .array([.string("a")]), "duration_ms": .number(50)])
            XCTAssertTrue(held.isError, held.text)
            XCTAssertTrue(input.holdKeysCalls.isEmpty)

            let step = call(server(screen), "run_steps", ["steps": .array([.string("type: 123456")])])
            XCTAssertTrue(step.isError, step.text)
            XCTAssertTrue(input.typeCalls.isEmpty)
        }
    }

    func testATapOnThePasscodeKeypadIsRefused() {
        let result = call(server(passcodeKeypad), "tap", ["x": .number(80), "y": .number(320)])
        XCTAssertTrue(result.isError, result.text)
        XCTAssertTrue(result.text.contains("passcode keypad"), result.text)
        XCTAssertTrue(input.tapCalls.isEmpty)
    }

    func testTypingOnAnUnreadableScreenIsRefused() {
        let typed = call(server(nil), "type_text", ["text": .string("hello")])
        XCTAssertTrue(typed.isError)
        XCTAssertTrue(typed.text.contains("could not be read"), typed.text)
        XCTAssertTrue(input.typeCalls.isEmpty)
    }

    func testTypingARemarkInMotiveStillGoesThrough() {
        let typed = call(server([el("Add Remark"), el("On Duty")]), "type_text", ["text": .string("Fuel")])
        XCTAssertFalse(typed.isError, typed.text)
        XCTAssertEqual(input.typeCalls, ["Fuel"])
    }

    // MARK: - Found by the attack pass (22 Dec 2026)

    func testMoreWaysOfAskingForASecretAreTold() {
        for text in ["Enter Card PIN", "Security code", "Enter the code we sent to (•••) •••-1234",
                     "Use your passkey"] {
            XCTAssertTrue(SecretScreenGuard.showsSecretEntry([el(text)]), text)
        }
    }

    /// An app's own PIN pad has digits and no letters.
    func testADigitOnlyPinPadUnderAPromptIsAPasscodeKeypad() {
        var pad: [TapPoint] = [el("Enter your PIN", 200, 150)]
        for digit in 0...9 {
            let x = Double(80 + (digit % 3) * 120)
            let y = Double(300 + digit * 40)
            pad.append(el(String(digit), x, y))
        }
        XCTAssertTrue(SecretScreenGuard.showsPasscodeKeypad(pad))
        let result = call(server(pad), "tap", ["x": .number(80), "y": .number(300)])
        XCTAssertTrue(result.isError, result.text)
        XCTAssertTrue(input.tapCalls.isEmpty)
    }

    /// Motive's log grid prints its hours as single digits: that is no PIN pad,
    /// so typing a remark there still goes through.
    func testAnHourGridIsNoSecretScreen() {
        let ticks: [String] = ["M", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "N", "Add Remark"]
        var grid: [TapPoint] = []
        for (offset, text) in ticks.enumerated() {
            grid.append(el(text, Double(20 + offset * 25), 400))
        }
        XCTAssertFalse(SecretScreenGuard.showsSecretEntry(grid))
        XCTAssertFalse(SecretScreenGuard.showsPasscodeKeypad(grid))
        let typed = call(server(grid), "type_text", ["text": .string("Fuel")])
        XCTAssertFalse(typed.isError, typed.text)
    }

    /// A frame caught between two screens reads blank and proves nothing.
    func testABlankFrameRefusesTyping() {
        let describer = StubDescriber()
        describer.describeResult = ScreenDescriber.DescribeResult(elements: [], screenshotBase64: "",
                                                                  screenBlank: true)
        XCTAssertNotNil(BlockedAppTapGuard.keyInputRefusal(
            pressesReturn: false, bridge: StubBridge(), describer: describer,
            policy: PermissionPolicy(skipPermissions: true, config: nil)))
    }
}
