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
// ABOUTME: Layers a project folder's permissions.json on the home folder's so that it can only take tools and apps away.
// ABOUTME: A downloaded project's file must never hand an AI app a tool, an app or a word the owner did not open (Pocket M2).

import Foundation

extension PermissionConfig {

    /// This config with `project`'s restrictions added: its deny list,
    /// blocked, gated, look-only and confirm lists, never-tap and ask-first words,
    /// and driving mode when this config has it off. Its allow list and
    /// per-app rules open tools, so they are not read.
    public func narrowed(by project: PermissionConfig) -> PermissionConfig {
        var result = self
        result.deny = Self.union(deny, project.deny)
        result.blockedApps = Self.union(blockedApps, project.blockedApps)
        result.lookOnlyApps = Self.union(lookOnlyApps, project.lookOnlyApps)
        result.gatedApps = Self.union(gatedApps, project.gatedApps)
        result.skipElements = Self.union(skipElements, project.skipElements)
        result.confirmElements = Self.union(confirmElements, project.confirmElements)
        if let words = project.askFirst {
            result.askFirst = (askFirst ?? [:]).merging(words) { mine, theirs in
                Self.union(mine, theirs) ?? []
            }
        }
        if driving?.on != true, project.driving?.on == true {
            result.driving = project.driving
        }
        return result
    }

    /// Both lists, in order, without repeats; nil when both are nil.
    static func union(_ first: [String]?, _ second: [String]?) -> [String]? {
        guard first != nil || second != nil else { return nil }
        var seen = Set<String>()
        return ((first ?? []) + (second ?? [])).filter { seen.insert($0.lowercased()).inserted }
    }
}
