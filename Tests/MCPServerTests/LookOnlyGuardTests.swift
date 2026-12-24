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
// ABOUTME: Tests Pocket B3: in a look-only app only the read-only tools run, and an unknown front app takes no input.
// ABOUTME: Also the front-app record: launch_app names the app, and anything that may leave it forgets it.

import XCTest
import HelperLib
@testable import mirroir_mcp

final class LookOnlyGuardTests: XCTestCase {

    private let policy = PermissionPolicy(
        skipPermissions: false,
        config: PermissionConfig(allow: ["*"], lookOnlyApps: ["Comdata", "Sidekick"]))

    private func refusal(_ tool: String, _ front: FrontApp, _ args: [String: JSONValue] = [:]) -> String? {
        LookOnlyGuard.refusal(tool: tool, arguments: args, policy: policy, front: front)
    }

    func testInputIsRefusedInALookOnlyAppAndReadingIsAllowed() {
        for tool in ["tap", "type_text", "swipe", "press_key", "long_press", "drag", "scroll_to", "touch"] {
            XCTAssertTrue(refusal(tool, .app("Comdata"))?.contains("look-only") == true, tool)
            XCTAssertTrue(refusal(tool, .app("sidekick"))?.contains("look-only") == true, "\(tool), any case")
        }
        for tool in ["screenshot", "describe_screen", "notifications"] {
            XCTAssertNil(refusal(tool, .app("Comdata")), tool)
        }
    }

    func testLeavingOrOpeningAnAppIsAllowedWhateverIsInFront() {
        for front: FrontApp in [.app("Comdata"), .unknown] {
            XCTAssertNil(refusal("press_home", front))
            XCTAssertNil(refusal("launch_app", front))
        }
    }

    /// Motive is Pocket's purpose: full access.
    func testAFullAccessAppTakesInput() {
        XCTAssertNil(refusal("tap", .app("Motive")))
        XCTAssertNil(refusal("type_text", .app("Motive")))
    }

    func testAnUnknownFrontAppTakesNoInputWhileAnyAppIsLookOnly() {
        let refused = refusal("tap", .unknown)
        XCTAssertTrue(refused?.contains("launch_app") == true, refused ?? "nil")
        let open = PermissionPolicy(skipPermissions: false, config: PermissionConfig(allow: ["*"]))
        XCTAssertNil(LookOnlyGuard.refusal(tool: "tap", arguments: [:], policy: open, front: .unknown),
                     "with no look-only app nothing waits on the front app")
    }

    func testGenerateSkillIsCheckedAgainstTheAppItExplores() {
        XCTAssertNotNil(refusal("generate_skill", .unknown, ["app_name": .string("Comdata")]))
        XCTAssertNil(refusal("generate_skill", .unknown, ["app_name": .string("Motive")]))
    }

    // MARK: - The front-app record

    func testLaunchNamesTheAppAndLeavingForgetsIt() {
        let tracker = FrontAppTracker()
        XCTAssertEqual(tracker.current, .unknown, "a new server knows no app")
        LookOnlyGuard.observe(tool: "launch_app", arguments: ["name": .string("Motive")], succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .app("Motive"))
        LookOnlyGuard.observe(tool: "tap", arguments: [:], succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .app("Motive"), "a tap inside the app keeps it")
        for leaving in ["press_home", "press_app_switcher", "spotlight", "open_url", "open_notification",
                        "reset_app", "restart_mirroring", "switch_target"] {
            tracker.opened("Motive")
            LookOnlyGuard.observe(tool: leaving, arguments: [:], succeeded: true, tracker: tracker)
            XCTAssertEqual(tracker.current, .unknown, leaving)
        }
    }

    func testAFailedLaunchForgetsTheApp() {
        let tracker = FrontAppTracker()
        tracker.opened("Motive")
        LookOnlyGuard.observe(tool: "launch_app", arguments: ["name": .string("Comdata")], succeeded: false, tracker: tracker)
        XCTAssertEqual(tracker.current, .unknown)
    }

    func testMirroringsHomeShortcutForgetsTheApp() {
        let tracker = FrontAppTracker()
        tracker.opened("Motive")
        LookOnlyGuard.observe(tool: "press_key",
                              arguments: ["key": .string(MirroringShortcutKeys.home), "modifiers": .array([.string("command")])],
                              succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .unknown)
    }

    func testSkillStepsNameAndForgetTheAppToo() {
        let tracker = FrontAppTracker()
        LookOnlyGuard.observe(step: .launch(appName: "Motive"), succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .app("Motive"))
        LookOnlyGuard.observe(step: .home, succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .unknown)
    }

    // MARK: - Found by the attack pass (22 Dec 2026)

    /// generate_skill names an app but proves nothing opened: it must not let
    /// an AI app claim Motive is in front while a look-only app is.
    func testGenerateSkillForgetsTheAppInsteadOfNamingIt() {
        let tracker = FrontAppTracker()
        tracker.opened("Comdata")
        LookOnlyGuard.observe(tool: "generate_skill", arguments: ["app_name": .string("Motive")],
                              succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .unknown)
    }

    /// Spotlight opens its top hit for a near-miss name, so the name is matched loosely.
    func testANearMissNameOfALookOnlyAppIsStillLookOnly() {
        for name in ["Comdat", "Comdata.", "Com-data", "COMDATA", "Cmdata"] {
            XCTAssertNotNil(refusal("tap", .app(name)), name)
        }
        XCTAssertNil(refusal("tap", .app("Maps")))
        XCTAssertNotNil(refusal("generate_skill", .unknown, ["app_name": .string("Comdat")]))
    }

    func testSetNetworkForgetsTheApp() {
        let tracker = FrontAppTracker()
        tracker.opened("Motive")
        LookOnlyGuard.observe(tool: "set_network", arguments: [:], succeeded: true, tracker: tracker)
        XCTAssertEqual(tracker.current, .unknown)
    }

    // MARK: - The Home Screen (24 Dec 2026)

    private let home = FrontApp.springBoard(labels: ["finance", "comdata", "motive"], folder: nil)

    /// A tracker whose screen reads as `screen` (nil: no SpringBoard screen).
    private func tracker(reading screen: FrontApp?, front: FrontApp = .unknown) -> FrontAppTracker {
        let tracker = FrontAppTracker()
        tracker.saw(front)
        tracker.setSpringBoardReader { _, _ in screen }
        return tracker
    }

    func testTheHomeScreenTakesInputWhenItReadsAsOne() {
        let board = tracker(reading: home)
        for tool in ["tap", "swipe", "long_press"] {
            XCTAssertNil(LookOnlyGuard.serverRefusal(tool: tool, arguments: [:], policy: policy, tracker: board), tool)
        }
        XCTAssertEqual(board.current, home, "the read is recorded")
    }

    func testAnUnknownScreenThatIsNotTheHomeScreenStillTakesNoInput() {
        let other = tracker(reading: nil)
        XCTAssertNotNil(LookOnlyGuard.serverRefusal(tool: "swipe", arguments: [:], policy: policy, tracker: other))
        XCTAssertEqual(other.current, .unknown)
    }

    /// The record alone never lets input through: the screen is read again.
    func testARecordedHomeScreenIsReadAgainBeforeInput() {
        let left = tracker(reading: nil, front: home)
        XCTAssertNotNil(LookOnlyGuard.serverRefusal(tool: "tap", arguments: [:], policy: policy, tracker: left))
        XCTAssertEqual(left.current, .unknown, "the stale record is forgotten")
    }

    func testANamedAppIsNotReadAsTheHomeScreen() {
        let comdata = tracker(reading: home, front: .app("Comdata"))
        XCTAssertNotNil(LookOnlyGuard.serverRefusal(tool: "tap", arguments: [:], policy: policy, tracker: comdata),
                        "a look-only app stays look-only whatever its screen looks like")
    }

    func testATapOnTheHomeScreenThatOpensAnAppForgetsIt() {
        let opened = tracker(reading: nil, front: home)
        LookOnlyGuard.observe(tool: "tap", arguments: [:], succeeded: true, tracker: opened)
        XCTAssertEqual(opened.current, .unknown)
        let folder = FrontApp.springBoard(labels: ["finance"], folder: "finance")
        let inFolder = tracker(reading: folder, front: home)
        LookOnlyGuard.observe(tool: "tap", arguments: [:], succeeded: true, tracker: inFolder)
        XCTAssertEqual(inFolder.current, folder, "a tap that opened a folder keeps SpringBoard")
    }

    func testASkillStepOnTheHomeScreenReadsTheScreenAgain() {
        let left = tracker(reading: nil, front: home)
        LookOnlyGuard.observe(step: .tap(label: "Comdata"), succeeded: true, tracker: left)
        XCTAssertEqual(left.current, .unknown, "the step opened an app")
        let stayed = tracker(reading: home, front: home)
        LookOnlyGuard.observe(step: .tap(label: "Finance"), succeeded: true, tracker: stayed)
        XCTAssertEqual(stayed.current, home)
    }

    /// Attack pass, 24 Dec 2026: run_steps (a repeat's turns, a condition's
    /// action) must read the screen for every action, not trust the record.
    func testEveryStepWithNoNamedAppReadsTheScreen() {
        let opened = tracker(reading: nil, front: home)
        let front = LookOnlyGuard.front(for: "tap", arguments: [:], policy: policy, tracker: opened)
        XCTAssertEqual(front, .unknown)
        XCTAssertNotNil(LookOnlyGuard.refusal(tool: "tap", arguments: [:], policy: policy, front: front))
    }

    /// A scene drives the phone with no check per action.
    func testASceneStepNeedsANamedApp() {
        XCTAssertEqual(LookOnlyGuard.refusal(tool: "run_steps", arguments: [:], policy: policy, front: home),
                       LookOnlyGuard.sceneRefusal)
        XCTAssertNil(LookOnlyGuard.refusal(tool: "run_steps", arguments: [:], policy: policy, front: .app("Motive")))
    }

    /// Attack pass: a launch that names an app while the screen is read wins.
    func testALaunchDuringAReadIsNotOverwritten() {
        let board = FrontAppTracker()
        let home = self.home
        board.setSpringBoardReader { _, _ in
            board.opened("Comdata")
            return home
        }
        XCTAssertEqual(board.refreshFromScreen([:]), .app("Comdata"))
        XCTAssertEqual(board.current, .app("Comdata"))
    }
}
