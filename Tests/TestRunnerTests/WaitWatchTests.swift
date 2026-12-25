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
// ABOUTME: Tests that a wait ends early when the phone is out of reach, and what its log line counts.
// ABOUTME: The session is a stub whose state a test sets; no phone or window is involved.

import XCTest
@testable import HelperLib
@testable import mirroir_mcp

final class WaitWatchTests: XCTestCase {

    private func executor(bridge: StubBridge, timeout: Int) -> (StepExecutor, StubDescriber) {
        let describer = StubDescriber()
        describer.describeResult = ScreenDescriber.DescribeResult(elements: [
            TapPoint(text: "Logs", tapX: 40, tapY: 120, confidence: 0.9),
        ], screenshotBase64: "img")
        let executor = StepExecutor(
            bridge: bridge, input: StubInput(), describer: describer, capture: StubCapture(),
            config: StepExecutorConfig(waitForTimeoutSeconds: timeout, settlingDelayMs: 0,
                                       screenshotDir: NSTemporaryDirectory(), dryRun: false))
        return (executor, describer)
    }

    func testAWaitStopsEarlyWhenThePhoneIsPickedUp() {
        let bridge = StubBridge()
        bridge.state = .paused
        let (executor, _) = executor(bridge: bridge, timeout: 30)
        let start = Date()
        let result = executor.execute(step: .waitFor(label: "Saved!", timeoutSeconds: 30), stepIndex: 0, skillName: "t")
        XCTAssertEqual(result.status, .failed)
        XCTAssertLessThan(Date().timeIntervalSince(start), 15, "the wait does not run out its 30 seconds")
        XCTAssertTrue(result.message?.contains("can't be reached") == true, result.message ?? "no message")
        XCTAssertTrue(result.message?.contains("did not run") == true, result.message ?? "no message")
    }

    func testAConnectedWaitStillRunsOutItsTime() {
        let (executor, _) = executor(bridge: StubBridge(), timeout: 1)
        let result = executor.execute(step: .waitFor(label: "Saved!", timeoutSeconds: 1), stepIndex: 0, skillName: "t")
        XCTAssertEqual(result.status, .failed)
        XCTAssertTrue(result.message?.hasPrefix("Timed out waiting") == true, result.message ?? "no message")
    }

    func testABriefDropIsWaitedOut() {
        var watch = WaitWatch()
        XCTAssertFalse(watch.isUnreachable(.paused, now: 0))
        XCTAssertFalse(watch.isUnreachable(.paused, now: 2))
        XCTAssertFalse(watch.isUnreachable(.connected, now: 2.5))
        XCTAssertFalse(watch.isUnreachable(.paused, now: 4), "the clock starts again after a reconnect")
        XCTAssertFalse(watch.isUnreachable(.paused, now: 6))
        XCTAssertTrue(watch.isUnreachable(.paused, now: 7))
    }

    func testAClosedWindowCountsAsOutOfReach() {
        for state in [WindowState.notRunning, .minimized, .noWindow] {
            var watch = WaitWatch()
            XCTAssertFalse(watch.isUnreachable(state, now: 0))
            XCTAssertTrue(watch.isUnreachable(state, now: 3), "\(state)")
        }
    }

    func testTheSummaryCountsLooksAndChangesWithoutScreenText() {
        var watch = WaitWatch()
        XCTAssertFalse(watch.saw(["Private words"], inFront: false))
        XCTAssertFalse(watch.saw(["Private words"], inFront: true))
        XCTAssertFalse(watch.saw(nil, inFront: false), "an unreadable look is not a change")
        XCTAssertTrue(watch.saw(["Other words"], inFront: false))
        let line = watch.summary(found: false, seconds: 15, quickLookChanged: true)
        XCTAssertEqual(line, "ran out after 15.0s, looks=4 changes=1 in_front=1; quick look after: changed")
        XCTAssertFalse(line.contains("words"))
    }

    func testTheMessageQuotesWhatTheWindowSays() {
        let block = SessionBlock(quoted: ["iPhone in Use", "[Connect]"], move: .clearOnMac)
        let message = WaitWatch.unreachableMessage(targetName: "iphone", state: .paused, block: block)
        XCTAssertTrue(message.contains("iPhone in Use"), message)
    }
}
