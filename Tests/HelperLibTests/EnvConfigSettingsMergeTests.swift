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
// ABOUTME: Tests that only the home folder's settings.json is read (Pocket M2), or the file MIRROIR_SETTINGS_FILE names.
// ABOUTME: A project folder's settings.json would let a downloaded project change what Pocket drives, so it is ignored.

import XCTest
@testable import HelperLib

final class EnvConfigSettingsMergeTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("EnvConfigSettingsMergeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func write(_ json: String, named name: String) throws -> String {
        let url = directory.appendingPathComponent(name)
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    /// Write `json` as the settings.json of a new config directory, and return the directory.
    private func configDir(_ name: String, settings json: String) throws -> String {
        let dir = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try json.write(to: dir.appendingPathComponent(EnvConfig.settingsFileName),
                       atomically: true, encoding: .utf8)
        return dir.path
    }

    func testTheHomeFoldersSettingsAreRead() throws {
        let global = try configDir("global", settings: #"{"agent": "global-agent", "keyboardLayout": "German"}"#)
        let loaded = EnvConfig.loadSettings(environment: [:], globalConfigDir: global)
        XCTAssertEqual(loaded["agent"] as? String, "global-agent")
        XCTAssertEqual(loaded["keyboardLayout"] as? String, "German")
    }

    /// Pocket M2: the folder the server starts from has no say. The loader is
    /// not even given it, and the process's own settings come from the home folder.
    func testAProjectFoldersSettingsFileIsNeverRead() throws {
        let global = try configDir("global", settings: #"{"keyboardLayout": "German"}"#)
        _ = try configDir("project/.mirroir-mcp", settings: #"{"mirroringBundleID": "com.example.other"}"#)
        let loaded = EnvConfig.loadSettings(environment: [:], globalConfigDir: global)
        XCTAssertEqual(loaded.keys.sorted(), ["keyboardLayout"])
    }

    func testAMissingHomeFileLoadsNothing() {
        let absent = directory.appendingPathComponent("absent").path
        XCTAssertTrue(EnvConfig.loadSettings(environment: [:], globalConfigDir: absent).isEmpty)
    }

    func testSettingsFileVariableReplacesTheHomeFile() throws {
        let global = try configDir("global", settings: #"{"keyboardLayout": "German"}"#)
        let only = try write(#"{"screenDescriberMode": "ocr"}"#, named: "only.json")
        let loaded = EnvConfig.loadSettings(environment: [EnvConfig.settingsFileVariable: only],
                                            globalConfigDir: global)
        XCTAssertEqual(loaded.keys.sorted(), ["screenDescriberMode"])
    }

    func testSettingsFileVariableNamingAMissingFileLoadsNothing() throws {
        let global = try configDir("global", settings: #"{"keyboardLayout": "German"}"#)
        let absent = directory.appendingPathComponent("absent.json").path
        let loaded = EnvConfig.loadSettings(environment: [EnvConfig.settingsFileVariable: absent],
                                            globalConfigDir: global)
        XCTAssertTrue(loaded.isEmpty)
    }

    func testEmptySettingsFileVariableIsIgnored() throws {
        let global = try configDir("global", settings: #"{"keyboardLayout": "German"}"#)
        let loaded = EnvConfig.loadSettings(environment: [EnvConfig.settingsFileVariable: ""],
                                            globalConfigDir: global)
        XCTAssertEqual(loaded.keys.sorted(), ["keyboardLayout"])
    }

    func testAMalformedHomeFileLoadsNothing() throws {
        let global = try configDir("global", settings: "[1, 2, 3]")
        XCTAssertTrue(EnvConfig.loadSettings(environment: [:], globalConfigDir: global).isEmpty)
    }
}
