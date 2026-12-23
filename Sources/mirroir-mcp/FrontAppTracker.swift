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
// ABOUTME: Remembers which app Pocket last opened on the phone, so look-only apps and ask-first words know the app in front.
// ABOUTME: iPhone Mirroring shows pixels, not an app name: only launch_app names the app, and anything that may leave it forgets it.

import Foundation
import HelperLib

/// The app in front of the phone, as far as Pocket can tell.
enum FrontApp: Equatable, Sendable {
    /// Nothing Pocket did names the app in front: the server just started, or
    /// a call went home, opened a link or notification, or switched apps.
    case unknown
    /// The app `launch_app` (or a skill's launch step) opened last.
    case app(String)

    /// The app's name, or nil when it is not known.
    var name: String? {
        if case .app(let name) = self { return name }
        return nil
    }

    /// The ask-first words in force: the front app's, or every app's when the
    /// app in front is not known, so an unknown app never clears a signature.
    func askFirstWords(_ policy: PermissionPolicy) -> [String] {
        if let name { return policy.askFirstWords(for: name) }
        let apps = Set(PermissionPolicy.defaultAskFirst.keys).union((policy.config?.askFirst ?? [:]).keys)
        return apps.sorted().flatMap { policy.askFirstWords(for: $0) }
    }
}

/// The front app for the whole process (session accumulator): set by a launch,
/// forgotten by anything that may leave the app. Every server in the process
/// drives one phone through one mirroring window, so one record serves them.
final class FrontAppTracker: @unchecked Sendable {

    /// The process's record.
    static let shared = FrontAppTracker()

    private let lock = NSLock()
    private var state: FrontApp = .unknown

    /// The app in front now.
    var current: FrontApp {
        lock.lock(); defer { lock.unlock() }
        return state
    }

    /// `name` was opened and is in front.
    func opened(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        lock.lock(); defer { lock.unlock() }
        state = trimmed.isEmpty ? .unknown : .app(trimmed)
    }

    /// The app in front may have changed to one Pocket cannot name.
    func forget() {
        lock.lock(); defer { lock.unlock() }
        state = .unknown
    }
}
