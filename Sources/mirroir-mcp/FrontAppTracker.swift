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
// ABOUTME: iPhone Mirroring shows pixels, not an app name: launch_app names the app, a strong screen match names the Home Screen, anything else forgets.

import Foundation
import HelperLib

/// The app in front of the phone, as far as Pocket can tell.
enum FrontApp: Equatable, Sendable {
    /// Nothing Pocket did names the app in front: the server just started, or
    /// a call went home, opened a link or notification, or switched apps.
    case unknown
    /// The app `launch_app` (or a skill's launch step) opened last.
    case app(String)
    /// The Home Screen, or a folder opened from it (`folder`), as
    /// `SpringBoardRecognizer` read it; `labels` are the Home Screen's icon
    /// labels, folded. Checked against the screen again before every input.
    case springBoard(labels: Set<String>, folder: String?)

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
    private var reader: (@Sendable ([String: JSONValue], FrontApp) -> FrontApp?)?

    /// Set how a SpringBoard screen is read for the target a call names
    /// (`SpringBoardRecognizer` over a fresh screen read).
    func setSpringBoardReader(_ read: @escaping @Sendable ([String: JSONValue], FrontApp) -> FrontApp?) {
        lock.lock(); defer { lock.unlock() }
        reader = read
    }

    /// Read the screen of the target a call with `arguments` names and
    /// record what it shows: a SpringBoard screen, or unknown when it is
    /// none, could not be read or no reader is set. The read runs outside the
    /// lock, so the record changes only if nothing else changed it meanwhile
    /// (a launch that named an app wins). Returns the record after.
    @discardableResult
    func refreshFromScreen(_ arguments: [String: JSONValue]) -> FrontApp {
        lock.lock()
        let read = reader, before = state
        lock.unlock()
        let seen = read?(arguments, before) ?? .unknown
        lock.lock(); defer { lock.unlock() }
        if state == before { state = seen }
        return state
    }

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

    /// The screen was read and recognized as `front` (tests and replays).
    func saw(_ front: FrontApp) {
        lock.lock(); defer { lock.unlock() }
        state = front
    }

    /// The app in front may have changed to one Pocket cannot name.
    func forget() {
        lock.lock(); defer { lock.unlock() }
        state = .unknown
    }
}
