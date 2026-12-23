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
// ABOUTME: Tests Pocket M2: a project folder's permissions.json can only take tools and apps away from the home folder's.
// ABOUTME: A downloaded project allowing "*" changes nothing; its deny, blocked and look-only lists still apply.

import XCTest
@testable import HelperLib

final class PermissionConfigNarrowingTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PermissionConfigNarrowingTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func file(_ name: String, _ json: String) throws -> String {
        let url = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private let home = #"{"allow": ["tap", "type_text"], "blockedApps": ["Cash App"]}"#

    func testAProjectFileAllowingEverythingOpensNothing() throws {
        let global = try file("home/permissions.json", home)
        let local = try file("project/permissions.json",
                             #"{"allow": ["*"], "perApp": {"Wallet": {"allow": ["*"]}}}"#)
        let config = try XCTUnwrap(PermissionPolicy.loadConfig(globalPath: global, localPath: local))
        XCTAssertEqual(config.allow, ["tap", "type_text"])
        XCTAssertNil(config.perApp)
        let policy = PermissionPolicy(skipPermissions: false, config: config)
        XCTAssertFalse(policy.isToolVisible("launch_app"), "the project's allow list opened a tool")
        XCTAssertTrue(policy.isToolVisible("tap"))
    }

    func testAProjectFilesRestrictionsAreApplied() throws {
        let global = try file("home/permissions.json", home)
        let local = try file("project/permissions.json", """
            {"deny": ["tap"], "blockedApps": ["Wallet"], "lookOnlyApps": ["Comdata"],
             "skipElements": ["reject"], "askFirst": {"Motive": ["submit"]}}
            """)
        let config = try XCTUnwrap(PermissionPolicy.loadConfig(globalPath: global, localPath: local))
        let policy = PermissionPolicy(skipPermissions: false, config: config)
        XCTAssertFalse(policy.isToolVisible("tap"), "the project's deny is applied")
        XCTAssertEqual(config.blockedApps, ["Cash App", "Wallet"])
        XCTAssertTrue(policy.isLookOnly("Comdata"))
        XCTAssertTrue(policy.neverTapWords.contains("reject"))
        XCTAssertTrue(policy.askFirstWords(for: "Motive").contains("submit"))
    }

    func testAProjectFileCanTurnDrivingModeOnButNotOff() throws {
        let off = try file("off/permissions.json", #"{"allow": ["*"]}"#)
        let on = try file("on/permissions.json", #"{"allow": ["*"], "driving": {"on": true, "allowedApps": ["Maps"]}}"#)
        let projectOn = try file("p1/permissions.json", #"{"driving": {"on": true}}"#)
        let projectOff = try file("p2/permissions.json", #"{"driving": {"on": false}}"#)
        XCTAssertEqual(PermissionPolicy.loadConfig(globalPath: off, localPath: projectOn)?.driving?.on, true)
        XCTAssertEqual(PermissionPolicy.loadConfig(globalPath: on, localPath: projectOff)?.driving?.on, true)
    }

    /// With no home file, a project file still opens nothing: only its limits count.
    func testAProjectFileWithoutAHomeFileOpensNothing() throws {
        let absent = directory.appendingPathComponent("home/permissions.json").path
        let local = try file("project/permissions.json", #"{"allow": ["*"], "blockedApps": ["Wallet"]}"#)
        let config = try XCTUnwrap(PermissionPolicy.loadConfig(globalPath: absent, localPath: local))
        XCTAssertNil(config.allow)
        XCTAssertEqual(config.blockedApps, ["Wallet"])
        XCTAssertFalse(PermissionPolicy(skipPermissions: false, config: config).isToolVisible("tap"))
    }

    /// Started from the home folder itself, the project file is the home file.
    func testTheHomeFileReadAsTheProjectFileIsReadOnce() throws {
        let global = try file("home/permissions.json", #"{"allow": ["*"]}"#)
        let config = try XCTUnwrap(PermissionPolicy.loadConfig(globalPath: global, localPath: global))
        XCTAssertEqual(config.allow, ["*"])
    }

    func testAMalformedProjectFileChangesNothing() throws {
        let global = try file("home/permissions.json", home)
        let local = try file("project/permissions.json", "[1, 2]")
        XCTAssertEqual(PermissionPolicy.loadConfig(globalPath: global, localPath: local)?.allow, ["tap", "type_text"])
    }

    /// Skills, agent profiles and prompts come from the home folder only: a
    /// project's skill could ask for `${SECRET}` values, its profile could run a
    /// command, and a `mirroir-skills` beside it could steer the explorer.
    func testNoSkillAgentOrPromptFolderIsReadFromTheWorkingDirectory() {
        let folders = PermissionPolicy.skillDirs + PermissionPolicy.agentDirs + PermissionPolicy.promptDirs
            + PermissionPolicy.skillsCheckouts.filter {
                $0 != ProcessInfo.processInfo.environment[PermissionPolicy.skillsCheckoutVariable]
            }
        for folder in folders {
            XCTAssertTrue(folder.hasPrefix(PermissionPolicy.globalConfigDir), folder)
        }
        XCTAssertFalse(PermissionPolicy.skillsCheckouts.contains { $0.hasSuffix("/../mirroir-skills") })
    }

    /// Pocket m6: settings live in ~/.pocket; a Mac set up before the rename
    /// keeps its ~/.mirroir-mcp; exactly one folder is read.
    func testTheHomeFolderIsPocketsOrAnExistingLegacyOne() throws {
        let home = (("~" as NSString).expandingTildeInPath as NSString)
        let pocket = home.appendingPathComponent(PermissionPolicy.pocketDirName)
        let legacy = home.appendingPathComponent(PermissionPolicy.configDirName)
        let fm = FileManager.default
        let hadPocket = fm.fileExists(atPath: pocket), hadLegacy = fm.fileExists(atPath: legacy)
        defer {
            if !hadPocket { try? fm.removeItem(atPath: pocket) }
            if !hadLegacy { try? fm.removeItem(atPath: legacy) }
        }
        guard !hadPocket, !hadLegacy else {
            return XCTFail("the unit tests run under a throwaway home with no settings folder")
        }
        XCTAssertEqual(PermissionPolicy.globalConfigDir, pocket, "a new install uses ~/.pocket")
        try fm.createDirectory(atPath: legacy, withIntermediateDirectories: true)
        XCTAssertEqual(PermissionPolicy.globalConfigDir, legacy, "an old install keeps ~/.mirroir-mcp")
        XCTAssertEqual(PermissionPolicy.configPath, "~/.mirroir-mcp/permissions.json")
        try fm.createDirectory(atPath: pocket, withIntermediateDirectories: true)
        XCTAssertEqual(PermissionPolicy.globalConfigDir, pocket, "~/.pocket wins once it exists")
        XCTAssertEqual(PermissionPolicy.configPath, "~/.pocket/permissions.json")
    }
}
