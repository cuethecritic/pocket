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
// ABOUTME: While a look-only app is in front, refuses every tool that sends input; only the read-only tools run.
// ABOUTME: When lookOnlyApps is set and the front app is not known, only launch_app and press_home run until an app is opened.

import Foundation
import HelperLib

/// Look-only apps (`lookOnlyApps` in permissions.json) are read, never
/// driven: their screens may show money, and a tap there could move it. The
/// app in front is what `FrontAppTracker` recorded, since iPhone Mirroring
/// names no app. When it is not known, input waits for `launch_app` to name
/// one: an unknown app may be a look-only one.
enum LookOnlyGuard {

    /// Tools that leave or open an app without acting inside it. They run
    /// whatever is in front; `launch_app` still refuses blockedApps.
    static let leaveTools: Set<String> = ["press_home", "launch_app"]

    /// Tools after which the app in front can no longer be named.
    /// `set_network` may leave Settings in front.
    static let leavingTools: Set<String> = [
        "press_home", "press_app_switcher", "spotlight", "open_url", "open_notification",
        "reset_app", "restart_mirroring", "switch_target", "set_network",
    ]

    /// How close to the top or bottom edge, in points, a swipe or drag starts
    /// when it may be iOS's Home or Notification Center gesture.
    static let edgeBand = 50.0

    /// Why a call to `tool` is refused with `front` in front, or nil when it
    /// may run: no app is look-only, the tool sends no input, or it only
    /// leaves or opens an app. `generate_skill` drives the app it names, so
    /// that app is the one checked.
    static func refusal(
        tool: String, arguments: [String: JSONValue], policy: PermissionPolicy, front: FrontApp
    ) -> String? {
        guard policy.hasLookOnlyApps, sendsInput(tool), !leaveTools.contains(tool) else { return nil }
        if tool == "generate_skill" {
            guard let app = arguments["app_name"]?.asString() else { return nil }
            return policy.isLookOnly(app) ? lookOnlyRefusal(tool: tool, app: app) : nil
        }
        switch front {
        case .app(let name):
            return policy.isLookOnly(name) ? lookOnlyRefusal(tool: tool, app: name) : nil
        case .unknown:
            return "Pocket cannot tell which app is in front, and some apps are look-only, so '\(tool)' "
                + "was not sent. Open the app to work in with launch_app first. No input was sent."
        }
    }

    /// The check in front of a call the server receives. `run_steps` is
    /// checked step by step instead (`InlineStepRunner`), since its first
    /// step may be the launch that names the app.
    static func serverRefusal(tool: String, arguments: [String: JSONValue], policy: PermissionPolicy) -> String? {
        guard !DrivingGuard.stepByStepTools.contains(tool) else { return nil }
        return refusal(tool: tool, arguments: arguments, policy: policy, front: FrontAppTracker.shared.current)
    }

    /// Whether `tool` sends input to the phone: driving mode's measure, plus
    /// `run_steps`, whose steps are each checked here as the tool they are.
    static func sendsInput(_ tool: String) -> Bool {
        DrivingGuard.sendsInput(tool) || tool == "run_steps"
    }

    /// The refusal for `tool` while look-only `app` is in front.
    static func lookOnlyRefusal(tool: String, app: String) -> String {
        "'\(app)' is a look-only app: while it is in front, only the read-only tools run "
            + "(screenshot, describe_screen), so '\(tool)' was not sent. No input was sent. "
            + AgentInstruction.userDecides
    }

    /// Record what a finished call to `tool` did to the app in front. A
    /// failed call changes nothing it was refused before; a failed launch may
    /// still have left the app, so it forgets.
    static func observe(
        tool: String, arguments: [String: JSONValue], succeeded: Bool, tracker: FrontAppTracker
    ) {
        switch tool {
        case "launch_app":
            if succeeded, let name = arguments["name"]?.asString() { tracker.opened(name) } else { tracker.forget() }
        case "generate_skill":
            // The explorer names an app but does not prove it opened it, and it
            // ends wherever its last screen was.
            tracker.forget()
        case "press_key":
            let key = arguments["key"]?.asString() ?? ""
            let modifiers = arguments["modifiers"]?.asStringArray() ?? []
            if let shortcut = MirroringShortcutKeys.equivalentTool(key: key, modifiers: modifiers),
               leavingTools.contains(shortcut) {
                tracker.forget()
            }
        case _ where leavingTools.contains(tool):
            tracker.forget()
        default:
            break
        }
    }

    /// Record what a finished skill step did to the app in front.
    static func observe(step: SkillStep, succeeded: Bool, tracker: FrontAppTracker) {
        switch step {
        case .launch(let name):
            if succeeded { tracker.opened(name) } else { tracker.forget() }
        case .condition(_, let action), .repeatUntil(_, _, let action), .expectChange(let action),
             .measure(_, let action, _, _):
            observe(step: action, succeeded: succeeded, tracker: tracker)
        default:
            if leavingTools.contains(InlineStepRunner.toolName(of: step)) { tracker.forget() }
        }
    }
}
