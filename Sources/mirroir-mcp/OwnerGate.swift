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
// ABOUTME: Asks the owner on the Mac's screen before an input a guard would refuse; only his click there lets it through.
// ABOUTME: With no asker set (tests, serve) every gate is the refusal it stands behind. See docs/POCKET-GATES.md.

import CoreFoundation
import Foundation
import HelperLib

/// One question for the owner.
struct GateQuestion: Equatable, Sendable {
    /// Pocket's own words for what is about to happen.
    let title: String
    /// What it happens to, with any screen text quoted (`quoted`).
    let detail: String
    /// What a yes covers beyond this one input, and for how long. Nil: this input only.
    var grant: Grant?

    /// A standing yes.
    struct Grant: Equatable, Sendable {
        let scope: String
        let seconds: TimeInterval
        /// True: a plain Allow grants it. False: only "Allow for now" does.
        let byDefault: Bool
    }

    /// Longest screen text a question shows.
    static let quoteLimit = 300

    /// `text` from the screen, on one line, cut to length and in quotes, so it
    /// cannot pass for Pocket's own words. `keepingEnd` cuts the front instead,
    /// for text whose last lines are the ones that matter.
    static func quoted(_ text: String, keepingEnd: Bool = false) -> String {
        let flat = text.components(separatedBy: .whitespacesAndNewlines.union(.controlCharacters))
            .filter { !$0.isEmpty }.joined(separator: " ").replacingOccurrences(of: "\"", with: "'")
        guard flat.count > quoteLimit else { return "\"" + flat + "\"" }
        return "\"" + (keepingEnd ? "…" + String(flat.suffix(quoteLimit)) : String(flat.prefix(quoteLimit)) + "…") + "\""
    }
}

/// What the owner clicked.
enum GateAnswer: Equatable, Sendable {
    case allow
    case allowForNow
    case decline
    case noAnswer
}

/// The gate for the whole process: one question at a time, and the standing
/// yeses given so far.
final class OwnerGate: @unchecked Sendable {

    /// The process's gate.
    static let shared = OwnerGate()

    /// How long a once-per-session yes lasts.
    static let sessionSeconds: TimeInterval = 8 * 60 * 60

    /// How long "Allow for now" on a delete lasts.
    static let forNowSeconds: TimeInterval = 60 * 60

    private let lock = NSLock()
    private var asker: (@Sendable (GateQuestion) -> GateAnswer)?
    private var grants: [String: Date] = [:]
    private var asking = false
    private var asked = 0
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    /// Set how the owner is asked. Until then every gate refuses.
    func setAsker(_ ask: @escaping @Sendable (GateQuestion) -> GateAnswer) {
        lock.lock(); defer { lock.unlock() }
        asker = ask
    }

    /// Whether the owner can be asked.
    var isArmed: Bool {
        lock.lock(); defer { lock.unlock() }
        return asker != nil
    }

    /// Whether a question is on the screen now. No input is sent meanwhile.
    var isAsking: Bool {
        lock.lock(); defer { lock.unlock() }
        return asking
    }

    /// How many questions were shown, so a caller can tell that time passed.
    var questionsAsked: Int {
        lock.lock(); defer { lock.unlock() }
        return asked
    }

    /// Whether a standing yes covers `scope` now.
    func holds(_ scope: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return grants[scope].map { $0 > now() } ?? false
    }

    /// What every input answers while a question is on the screen.
    static let busyRefusal = "Pocket is asking the owner about another step on the Mac's screen, so nothing else "
        + "is sent until he answers. No input was sent. Retry after that call returns."

    /// Nil when the owner allows what `refusal` would stop, now or by a standing
    /// yes; otherwise why it was not sent.
    func stop(_ refusal: String, asking question: GateQuestion) -> String? {
        lock.lock()
        guard let ask = asker else { lock.unlock(); return refusal }
        if let grant = question.grant, let until = grants[grant.scope], until > now() {
            lock.unlock()
            return nil
        }
        if asking { lock.unlock(); return Self.busyRefusal }
        asking = true
        asked += 1
        lock.unlock()
        let answer = ask(question)
        lock.lock(); defer { lock.unlock() }
        asking = false
        switch answer {
        case .allow, .allowForNow:
            if let grant = question.grant, grant.byDefault || answer == .allowForNow {
                grants[grant.scope] = now().addingTimeInterval(grant.seconds)
            }
            return nil
        case .decline:
            return "Pocket asked the owner on the Mac's screen and he did not allow it: \(question.title) "
                + "No input was sent. Do not try another way; ask him what he wants instead."
        case .noAnswer:
            return "Pocket asked the owner on the Mac's screen and got no answer in "
                + "\(Int(OwnerGateDialog.timeoutSeconds)) seconds: \(question.title) No input was sent. "
                + "Tell him a box will appear on the Mac, and retry when he is there."
        }
    }
}

/// The box on the Mac's screen.
enum OwnerGateDialog {

    /// How long the box waits. Shorter than the minute some clients give a call.
    static let timeoutSeconds: TimeInterval = 45

    /// `CFUserNotificationDisplayAlert`'s caution level and the answers in its
    /// low two bits: the default button, the alternate and the other one. The
    /// fourth value is a cancel or a timeout.
    static let cautionLevel: CFOptionFlags = 2
    static let answerMask: CFOptionFlags = 3

    /// The answer for a returned status and response. Don't allow is the
    /// default button, so Return declines.
    static func answer(status: Int32, response: CFOptionFlags) -> GateAnswer {
        guard status == 0 else { return .noAnswer }
        switch response & answerMask {
        case 0: return .decline
        case 1: return .allow
        case 2: return .allowForNow
        default: return .noAnswer
        }
    }

    /// Show `question` and wait for a click.
    static func ask(_ question: GateQuestion) -> GateAnswer {
        let offersForNow = question.grant.map { !$0.byDefault } ?? false
        var response: CFOptionFlags = answerMask
        let status = CFUserNotificationDisplayAlert(
            timeoutSeconds, cautionLevel, nil, nil, nil,
            ("Pocket: " + question.title) as CFString, question.detail as CFString,
            "Don't Allow" as CFString, "Allow" as CFString,
            offersForNow ? "Allow for Now" as CFString : nil, &response)
        return answer(status: status, response: response)
    }
}
