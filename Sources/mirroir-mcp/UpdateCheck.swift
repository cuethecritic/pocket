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
// ABOUTME: Version check. The npm registry holds upstream mirroir-mcp, not Pocket, so Pocket's status, check_health and doctor never ask it.
// ABOUTME: Doctor names where Pocket builds come from instead; the registry helpers stay for upstream's code and tests.

import Foundation
import HelperLib

/// Version checks. Pocket makes no network lookup: upstream publishes to the
/// npm registry, and its newest version says nothing about Pocket, so
/// `liveNotice` is always nil and `doctorCheck()` says where Pocket builds come
/// from. The comparison, notice and cache helpers below are upstream's,
/// kept pure and tested so an upstream merge applies cleanly; nothing in
/// Pocket feeds them a registry answer.
enum UpdateCheck {

    /// Whether a lookup may answer from a cache younger than `cacheLifetime`.
    enum CachePolicy {
        /// Reuse a cache younger than a day (status, check_health).
        case reuse
        /// Ask the registry now and store its answer (doctor).
        case refresh
    }

    /// How long a lookup, successful or not, is reused.
    static let cacheLifetime: TimeInterval = 24 * 60 * 60

    /// The last lookup: when it ran and what it found (nil when it failed).
    struct Cache: Codable, Equatable {
        let checkedAt: Date
        let latest: String?
    }

    /// Whether `candidate` is a later `X.Y.Z` than `current` (a leading `v` is ignored).
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let parse = { (version: String) -> [Int] in
            version.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
                .split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        }
        let lhs = parse(candidate), rhs = parse(current)
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    /// The line to show when `latest` is newer than `current`, else nil.
    static func notice(current: String, latest: String?) -> String? {
        guard let latest, isNewer(latest, than: current) else { return nil }
        return "mirroir-mcp \(latest) is available (this is \(current)). Run `mirroir-mcp update` "
            + "to see how to upgrade this install."
    }

    /// The newest version, from `cache` when the policy allows it and it is
    /// younger than a day, else from `fetch`, whose result (even a failure)
    /// becomes the new cache.
    static func latest(now: Date, policy: CachePolicy = .reuse, cache: Cache?, fetch: () -> String?,
                       store: (Cache) -> Void) -> String? {
        if policy == .reuse, let cache, now.timeIntervalSince(cache.checkedAt) < cacheLifetime {
            return cache.latest
        }
        let fresh = Cache(checkedAt: now, latest: fetch())
        store(fresh)
        return fresh.latest
    }

    /// Where Pocket's builds come from, said wherever upstream would point at npm.
    static let pocketBuildsSource = "Pocket builds come from the Pocket build workflow in cuethecritic/pocket "
        + "(docs/install-pocket.md#updating); the npm registry holds upstream mirroir-mcp, which has none of Pocket's guards"

    /// The notice for this binary: always nil for Pocket. The registry's newest
    /// version is upstream's, so comparing against it would tell Cue to replace
    /// Pocket with upstream.
    static func liveNotice() -> String? {
        nil
    }

    // MARK: - Doctor

    /// Doctor's version check for Pocket: no registry lookup, just where newer builds are.
    static func doctorCheck() -> DoctorCheck {
        DoctorCheck(name: "Pocket version", status: .passed,
                    detail: "\(MirroirVersion.current). \(pocketBuildsSource).", fixHint: nil)
    }

    /// Whether a newer release is published, from the registry's answer just
    /// now (`latest`, nil when it could not be reached); a warning, never a failure.
    static func doctorCheck(enabled: Bool, latest: String?,
                            current: String = MirroirVersion.current) -> DoctorCheck {
        let name = "mirroir-mcp version"
        guard enabled else {
            return DoctorCheck(name: name, status: .passed, detail: "\(current) (check off)", fixHint: nil)
        }
        guard let latest else {
            return DoctorCheck(name: name, status: .warned,
                               detail: "\(current) (the npm registry could not be reached to check for a newer release)",
                               fixHint: "Check the network, or run `mirroir-mcp update` later.")
        }
        guard let notice = notice(current: current, latest: latest) else {
            return DoctorCheck(name: name, status: .passed, detail: "\(current) (latest release)", fixHint: nil)
        }
        return DoctorCheck(name: name, status: .warned, detail: notice, fixHint: "Run `mirroir-mcp update`.")
    }
}
