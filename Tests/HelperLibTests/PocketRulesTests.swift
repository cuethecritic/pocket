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
// ABOUTME: Tests for PocketRules: the `pocket` section of permissions.json over the built-in words.
// ABOUTME: Covers parsing, built-ins that can't be removed, whole-word and regex matching, and safe defaults.

import Foundation
import Testing
@testable import HelperLib

@Suite("PocketRules")
struct PocketRulesTests {

    private func decode(_ json: String) throws -> PermissionConfig {
        try JSONDecoder().decode(PermissionConfig.self, from: Data(json.utf8))
    }

    @Test("the pocket section parses beside upstream's keys")
    func parsesSection() throws {
        let config = try decode("""
        {"allow": ["tap"], "blockedApps": ["Wallet"],
         "pocket": {"neverTap": ["Lock", "/^(ON|OFF|D|SB|PC|YM)$/"], "confirmTap": ["Book"],
                    "readOnlyApps": ["Motive", "Comdata"], "strictTypedText": false}}
        """)
        #expect(config.allow == ["tap"])
        #expect(config.blockedApps == ["Wallet"])
        let rules = PocketRules.resolve(config)
        #expect(rules.neverTap.contains("Lock"))
        #expect(rules.confirmTap.contains("Book"))
        #expect(rules.isReadOnly(app: "motive"))
        #expect(rules.isReadOnly(app: "Comdata"))
        #expect(!rules.isReadOnly(app: "Maps"))
        #expect(rules.strictTypedText == false)
    }

    @Test("the built-ins can't be taken away by the file")
    func builtInsStay() throws {
        let config = try decode(#"{"pocket": {"neverTap": [], "confirmTap": []}}"#)
        let rules = PocketRules.resolve(config)
        for word in PocketRules.builtInNeverTap { #expect(rules.neverTap.contains(word)) }
        for word in PocketRules.builtInConfirmTap { #expect(rules.confirmTap.contains(word)) }
        #expect(rules.neverTapMatch("Send") == "Send")
    }

    @Test("no file, or no pocket section, gives the built-ins with strict typing on")
    func safeDefaults() throws {
        let none = PocketRules.resolve(nil)
        #expect(none == PocketRules.builtIn)
        #expect(none.strictTypedText)
        #expect(none.readOnlyApps.isEmpty)
        let noSection = PocketRules.resolve(try decode(#"{"allow": ["tap"]}"#))
        #expect(noSection == PocketRules.builtIn)
    }

    @Test("a broken file fails to decode, so it resolves to the built-ins")
    func brokenFile() {
        let broken = try? decode(#"{"pocket": {"neverTap": "Send"}}"#)
        #expect(broken == nil)
        #expect(PocketRules.resolve(broken) == PocketRules.builtIn)
    }

    @Test("plain words match whole words in control-sized labels only")
    func wholeWords() {
        let rules = PocketRules.builtIn
        #expect(rules.neverTapMatch("Pay now") == "Pay")
        #expect(rules.neverTapMatch("SEND") == "Send")
        #expect(rules.neverTapMatch("Display") == nil)
        #expect(rules.neverTapMatch("Signal") == nil)
        #expect(rules.neverTapMatch("Kris Heffner: I'll send the list when it's ready") == nil)
        #expect(rules.confirmTapMatch("Confirm order") != nil)
        #expect(rules.confirmTapMatch("Load post for Texas today") == nil)
    }

    @Test("a /regex/ matches any text, case-insensitive, and a bad one never matches")
    func regexPatterns() {
        let rules = PocketRules(config: PocketConfig(neverTap: ["/^(ON|OFF|D|SB|PC|YM)$/", "/[unclosed/"]))
        #expect(rules.neverTapMatch("D") == "/^(ON|OFF|D|SB|PC|YM)$/")
        #expect(rules.neverTapMatch("off") == "/^(ON|OFF|D|SB|PC|YM)$/")
        #expect(rules.neverTapMatch("Dispatch") == nil)
    }

    @Test("the example file in docs parses and keeps the built-ins")
    func exampleFile() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/pocket-permissions.example.json")
        let config = try JSONDecoder().decode(PermissionConfig.self, from: Data(contentsOf: url))
        let rules = PocketRules.resolve(config)
        #expect(rules.isReadOnly(app: "Motive"))
        #expect(rules.neverTapMatch("Accept") == "Accept")
        #expect(rules.strictTypedText)
    }
}
