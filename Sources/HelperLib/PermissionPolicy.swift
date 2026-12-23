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
// ABOUTME: Fail-closed permission engine for MCP tool access control.
// ABOUTME: Gates mutating tools behind explicit opt-in via CLI flags or JSON config file.

import Foundation

/// Result of a permission check for a tool or app launch.
public enum PermissionDecision: Sendable, Equatable {
    case allowed
    case denied(reason: String)
}

/// Per-app tool rules layered on top of the global `allow` / `deny` lists.
/// Evaluated by `PermissionPolicy.checkTool(_:forApp:)` during exploration of
/// a specific app. Both fields are case-insensitive.
public struct AppToolRules: Codable, Sendable {
    /// Tools explicitly allowed for this app, even if the global rules would deny them.
    public var allow: [String]?
    /// Tools denied for this app, overriding the global allow list. Useful for
    /// locking down typing or URL opening while exploring a sensitive app.
    public var deny: [String]?

    public init(allow: [String]? = nil, deny: [String]? = nil) {
        self.allow = allow
        self.deny = deny
    }
}

/// Driving mode: the phone is on CarPlay and someone is driving with it.
/// Only the user switches it on, in `permissions.json`: the Mac cannot see
/// CarPlay, and the mirror shows the phone's own screen, never the car's.
/// While it is on, only the apps `allowedApps` names open, and each input
/// first reads the phone's screen and is refused when it shows navigation.
public struct DrivingRules: Codable, Sendable, Equatable {
    /// Whether driving mode is on.
    public var on: Bool
    /// The apps that may open while driving (case-insensitive). None when absent.
    public var allowedApps: [String]?

    public init(on: Bool, allowedApps: [String]? = nil) {
        self.on = on
        self.allowedApps = allowedApps
    }
}

/// JSON-decodable permission configuration loaded from ~/.mirroir-mcp/permissions.json.
/// The home folder's file decides; a project-local (<cwd>/.mirroir-mcp/) file can only
/// take tools and apps away (`narrowed(by:)`).
public struct PermissionConfig: Codable, Sendable {
    /// Whitelist of mutating tools to allow (case-insensitive).
    public var allow: [String]?
    /// Blocklist of tools to deny, overrides allow (case-insensitive).
    public var deny: [String]?
    /// App names that launch_app should refuse to open (case-insensitive).
    public var blockedApps: [String]?
    /// Element text patterns never to tap: the explorer skips them, and every
    /// direct tap on one is refused (`PermissionPolicy.neverTapWords`). They add
    /// to Pocket's default words and can never remove one.
    public var skipElements: [String]?
    /// Apps that may only be looked at: while one is in front, every tool that
    /// sends input is refused and only the read-only tools run.
    public var lookOnlyApps: [String]?
    /// Per app, words of controls only the owner taps: a tap on one is refused
    /// while that app is in front. They add to `PermissionPolicy.defaultAskFirst`.
    public var askFirst: [String: [String]]?
    /// Extra text patterns that make a skill step require confirmation before a
    /// run may execute it. Layered on top of
    /// `DestructiveStepDetector.builtInConfirmPatterns`, never replacing them —
    /// the built-ins are safety-critical. A pattern wrapped in slashes is a
    /// regular expression.
    public var confirmElements: [String]?
    /// Per-app tool rules. Keys are app display names (case-insensitive).
    /// When an app is being explored, its entry — if any — layers on top of the
    /// global `allow`/`deny` lists: per-app `deny` wins over global `allow`, and
    /// per-app `allow` opens tools that the global lists would close.
    public var perApp: [String: AppToolRules]?
    /// Driving mode. `PermissionPolicy` reads it from the file on every check,
    /// so switching it on or off needs no restart.
    public var driving: DrivingRules?

    public init(
        allow: [String]? = nil, deny: [String]? = nil,
        blockedApps: [String]? = nil, skipElements: [String]? = nil,
        confirmElements: [String]? = nil,
        perApp: [String: AppToolRules]? = nil,
        driving: DrivingRules? = nil,
        lookOnlyApps: [String]? = nil, askFirst: [String: [String]]? = nil
    ) {
        self.allow = allow
        self.deny = deny
        self.blockedApps = blockedApps
        self.skipElements = skipElements
        self.confirmElements = confirmElements
        self.perApp = perApp
        self.driving = driving
        self.lookOnlyApps = lookOnlyApps
        self.askFirst = askFirst
    }
}

/// Controls which MCP tools are visible and callable based on the config.
public struct PermissionPolicy: Sendable {
    /// When true, all tools are allowed regardless of config. Only tests set it:
    /// no command line, setting or environment variable reaches it.
    public let skipPermissions: Bool
    /// Optional config loaded from disk.
    public let config: PermissionConfig?
    /// Reads the driving rules as they are now: by default from
    /// `permissions.json` on every call, not from the `config` read at start.
    public let drivingSource: @Sendable () -> DrivingRules?

    /// Upstream's directory name for config files: the project-local folder,
    /// and the home folder of an install made before Pocket's own name.
    public static let configDirName = ".mirroir-mcp"

    /// Pocket's home settings folder name.
    public static let pocketDirName = ".pocket"

    /// Path to the home config directory: `~/.pocket` when it exists, else an
    /// existing `~/.mirroir-mcp` (an install from before the rename), else
    /// `~/.pocket`. Exactly one folder is read, so settings never mix.
    public static var globalConfigDir: String {
        homeConfigDir(home: ("~" as NSString).expandingTildeInPath)
    }

    /// `globalConfigDir` for the home folder `home`.
    static func homeConfigDir(home: String) -> String {
        let pocket = (home as NSString).appendingPathComponent(pocketDirName)
        let legacy = (home as NSString).appendingPathComponent(configDirName)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: pocket, isDirectory: &isDirectory), isDirectory.boolValue {
            return pocket
        }
        if FileManager.default.fileExists(atPath: legacy, isDirectory: &isDirectory), isDirectory.boolValue {
            return legacy
        }
        return pocket
    }

    /// Path to the project-local config directory (relative to current working directory).
    public static var localConfigDir: String {
        FileManager.default.currentDirectoryPath + "/" + configDirName
    }

    /// Display path for error messages (shows the home config path with tilde).
    public static var configPath: String {
        "~/" + (globalConfigDir as NSString).lastPathComponent + "/permissions.json"
    }

    /// Tools that are always visible and allowed (observation-only, no side effects).
    public static let readonlyTools: Set<String> = ToolTraits.tools { $0.readOnly }

    /// Tools that mutate iPhone state and require explicit permission.
    public static let mutatingTools: Set<String> = ToolTraits.tools { !$0.readOnly }

    /// Mutating tools that only move around the iPhone's UI or mirroir's own
    /// session: they open, close or reveal screens, but never change data in an
    /// app or on the device. Every other mutating tool can: a tap or a typed
    /// line may delete, send or buy, depending on what is on screen.
    public static let nonDestructiveTools: Set<String> = ToolTraits.tools { !$0.readOnly && !$0.destructive }

    /// Mutating tools that leave the same state however often they are called
    /// with the same arguments.
    public static let idempotentTools: Set<String> = ToolTraits.tools { !$0.readOnly && $0.idempotent }

    /// Tools that touch only files on this Mac, never the phone or another
    /// target: their world is closed (`openWorldHint: false`). Every other
    /// tool reads or drives a device the agent does not control alone.
    public static let closedWorldTools: Set<String> = ToolTraits.tools { $0.closedWorld }

    /// The MCP tool annotations for `name`, so a host can run observation
    /// without asking and ask before anything that changes the iPhone. A tool
    /// in neither set is annotated as destructive: an unknown tool is assumed
    /// to change something, and to act on the outside world. Every hint is
    /// written out, read-only tools included: a connector directory review
    /// flags a tool that leaves one to its default.
    public static func annotations(for name: String) -> [String: JSONValue] {
        let openWorld: JSONValue = .bool(!closedWorldTools.contains(name))
        if readonlyTools.contains(name) {
            return [
                "readOnlyHint": .bool(true),
                "destructiveHint": .bool(false),
                "idempotentHint": .bool(true),
                "openWorldHint": openWorld,
            ]
        }
        return [
            "readOnlyHint": .bool(false),
            "destructiveHint": .bool(!nonDestructiveTools.contains(name)),
            "idempotentHint": .bool(idempotentTools.contains(name)),
            "openWorldHint": openWorld,
        ]
    }

    public init(
        skipPermissions: Bool, config: PermissionConfig?,
        drivingSource: @escaping @Sendable () -> DrivingRules? = { PermissionPolicy.loadConfig()?.driving }
    ) {
        self.skipPermissions = skipPermissions
        self.config = config
        self.drivingSource = drivingSource
    }

    /// The driving rules while driving mode is on, nil otherwise. Neither
    /// `skipPermissions` nor any allow list turns it off.
    public var driving: DrivingRules? {
        guard let rules = drivingSource(), rules.on else { return nil }
        return rules
    }

    /// Whether `checkAppLaunch` can refuse any app right now, so a tap guard
    /// knows whether reading the screen for app icons is worth it.
    /// Words of controls Pocket never taps, whatever permissions.json says:
    /// a direct tap, long press, double tap or run_steps tap on one is refused.
    /// Approved by the owner on 20 Dec 2026. Matched as whole words, any case.
    public static let defaultNeverTapWords: [String] = [
        "delete", "remove", "erase", "pay", "send money", "transfer",
        "confirm purchase", "buy", "subscribe", "sign out",
        // The same actions under the other words iOS apps print for them.
        "log out", "signout", "logout", "checkout", "withdraw",
    ]

    /// The never-tap words in force: the defaults, then `skipElements`.
    public var neverTapWords: [String] {
        Self.defaultNeverTapWords + (config?.skipElements ?? [])
    }

    /// Per app, words of controls only the owner taps. Motive's certify and
    /// dispatcher-message buttons put his signature on a legal record or reach
    /// another person (owner's decision, 22 Dec 2026). Matched as whole words.
    public static let defaultAskFirst: [String: [String]] = [
        "Motive": ["certify", "agree", "send"],
    ]

    /// The ask-first words for `app` (case-insensitive): the defaults, then
    /// permissions.json's `askFirst`.
    public func askFirstWords(for app: String) -> [String] {
        let pick: ([String: [String]]) -> [String] = { table in
            table.filter { Self.appNamesClose($0.key, app) }.flatMap(\.value)
        }
        return pick(Self.defaultAskFirst) + pick(config?.askFirst ?? [:])
    }

    /// Whether `app` may only be looked at. A name close to a listed one
    /// counts: launch_app opens Spotlight's top hit, so "Comdat" or "Comdata."
    /// opens Comdata.
    public func isLookOnly(_ app: String) -> Bool {
        (config?.lookOnlyApps ?? []).contains { Self.appNamesClose($0, app) }
    }

    /// Whether two app names could open the same app from Spotlight: the same
    /// `AppNameKey`, one holding the other (three letters or more), or at most
    /// two letters apart. Erring toward "close" only adds a rule, never drops one.
    public static func appNamesClose(_ first: String, _ second: String) -> Bool {
        let a = AppNameKey.key(first), b = AppNameKey.key(second)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        if min(a.count, b.count) >= 3, a.contains(b) || b.contains(a) { return true }
        return min(a.count, b.count) >= 4 && editDistance(Array(a), Array(b)) <= 2
    }

    /// Levenshtein distance between two letter arrays.
    static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var previous = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let kept = row[j + 1]
                row[j + 1] = x == y ? previous : 1 + min(previous, row[j], row[j + 1])
                previous = kept
            }
        }
        return row[b.count]
    }

    /// Whether any app is look-only, so the front app must be known before input.
    public var hasLookOnlyApps: Bool { !(config?.lookOnlyApps ?? []).isEmpty }

    public var restrictsApps: Bool {
        !(config?.blockedApps ?? []).isEmpty || driving != nil
    }

    /// Check whether a tool is allowed to execute.
    ///
    /// Logic:
    /// 1. If skipPermissions is true, all tools are allowed.
    /// 2. If the tool is in the deny list, it is denied (deny overrides allow),
    ///    read-only tools included: an owner can switch off a tool that only reads.
    /// 3. Readonly tools are otherwise always allowed.
    /// 4. If the tool is in the allow list, it is allowed.
    /// 5. If an allow list exists but the tool is not in it, it is denied.
    /// 6. If no config or no allow list, mutating tools are denied (fail-closed).
    public func checkTool(_ toolName: String) -> PermissionDecision {
        let name = toolName.lowercased()

        if skipPermissions {
            return .allowed
        }

        if let denyList = config?.deny,
           denyList.contains(where: { $0.lowercased() == name }) {
            return .denied(reason:
                "Tool '\(toolName)' is blocked by deny list in permissions config. " +
                "Remove it from the deny list in \(Self.configPath) to allow it. "
                + AgentInstruction.userDecides)
        }

        if Self.readonlyTools.contains(where: { $0.lowercased() == name }) {
            return .allowed
        }

        if let allowList = config?.allow {
            if allowList.contains("*") {
                return .allowed
            }
            if allowList.contains(where: { $0.lowercased() == name }) {
                return .allowed
            }
            return .denied(reason:
                "Tool '\(toolName)' is not in the allow list. " +
                "Add it to the allow list in \(Self.configPath). "
                + AgentInstruction.userDecides)
        }

        return .denied(reason:
            "Tool '\(toolName)' requires explicit permission. " +
            "List it in the allow list in \(Self.configPath). "
            + AgentInstruction.userDecides)
    }

    /// Check a tool against global rules AND the per-app overrides (if any).
    /// Precedence, after the global `checkTool` decision is computed:
    ///   1. Per-app `deny` always wins (denies even a globally-allowed tool).
    ///   2. Per-app `allow` can open a tool that was globally denied.
    /// Readonly tools and `skipPermissions` behave exactly as in
    /// `checkTool` — per-app rules only affect mutating tools.
    public func checkTool(_ toolName: String, forApp appName: String) -> PermissionDecision {
        let baseline = checkTool(toolName)
        guard let rules = config?.perApp?[caseInsensitive: appName] else { return baseline }
        let name = toolName.lowercased()

        if let denyList = rules.deny,
           denyList.contains(where: { $0.lowercased() == name }) {
            return .denied(reason:
                "Tool '\(toolName)' is denied for app '\(appName)' by permissions.json perApp rules. "
                + "Remove it from perApp.\(appName).deny to allow it during this app's exploration. "
                + AgentInstruction.userDecides)
        }

        if case .denied = baseline,
           let allowList = rules.allow,
           allowList.contains(where: { $0.lowercased() == name }) {
            return .allowed
        }

        return baseline
    }

    /// Return the subset of `tools` that are denied for `appName` when per-app
    /// rules are taken into account. Used at exploration start to fail fast when
    /// the app's rules block something the explorer actually needs (e.g. `tap`).
    public func toolsDenied(
        for appName: String, requiredTools tools: [String]
    ) -> [String] {
        tools.filter {
            if case .denied = checkTool($0, forApp: appName) { return true }
            return false
        }
    }

    /// Check whether an app is allowed to be launched.
    public func checkAppLaunch(_ appName: String) -> PermissionDecision {
        // Compared as the launchers match names, so no spelling of a listed app
        // they would still open slips past the lists.
        if let blockedApps = config?.blockedApps, AppNameKey.contains(blockedApps, appName) {
            return .denied(reason:
                "App '\(appName)' is blocked by permissions config. " +
                "Remove it from blockedApps in \(Self.configPath) to allow launching it. "
                + AgentInstruction.userDecides)
        }

        if let driving, !AppNameKey.contains(driving.allowedApps ?? [], appName) {
            let allowed = (driving.allowedApps ?? []).joined(separator: ", ")
            return .denied(reason:
                "App '\(appName)' does not open while driving: driving mode is on, and only "
                + (allowed.isEmpty ? "no app is" : "\(allowed) are") + " listed in driving.allowedApps. "
                + "Add it there, or turn driving mode off, in \(Self.configPath). "
                + AgentInstruction.userDecides)
        }

        return .allowed
    }

    /// Whether a tool should appear in tools/list output.
    /// A tool is visible when it would be allowed: readonly tools unless the
    /// deny list names them, mutating tools only when permitted.
    public func isToolVisible(_ toolName: String) -> Bool {
        if case .allowed = checkTool(toolName) {
            return true
        }
        return false
    }

    /// Load permission config: the home folder's permissions.json, narrowed by
    /// a project-local one (Pocket M2). Nil when the home file is missing or
    /// malformed and no project file narrows it (fail-closed defaults).
    public static func loadConfig() -> PermissionConfig? {
        loadConfig(globalPath: globalConfigDir + "/permissions.json", localPath: localConfigDir + "/permissions.json")
    }

    /// `loadConfig()` over two given files. A project file in the home folder
    /// itself is the home file, read once.
    static func loadConfig(globalPath: String, localPath: String) -> PermissionConfig? {
        let global = readConfig(atPath: globalPath)
        let same = URL(fileURLWithPath: localPath).standardizedFileURL.resolvingSymlinksInPath()
            == URL(fileURLWithPath: globalPath).standardizedFileURL.resolvingSymlinksInPath()
        guard !same, FileManager.default.fileExists(atPath: localPath),
              let local = readConfig(atPath: localPath) else { return global }
        fputs("Note: \(localPath) can only take tools and apps away; the allow list is \(globalPath)'s\n", stderr)
        return (global ?? PermissionConfig()).narrowed(by: local)
    }

    /// One permissions.json, or nil when it is missing or malformed.
    static func readConfig(atPath path: String) -> PermissionConfig? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        do {
            return try JSONDecoder().decode(PermissionConfig.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        } catch {
            fputs("Warning: Failed to parse permissions config at \(path): \(error.localizedDescription)\n", stderr)
            return nil
        }
    }

    /// The skill directory: the home folder's only. A project folder's skills
    /// could ask the AI app to type `${SECRET}` values the server fills in, or
    /// override one of the owner's skills by name (Pocket M2).
    public static var skillDirs: [String] {
        [globalConfigDir + "/skills"]
    }

    /// Environment variable naming a mirroir-skills checkout. `mirroir-run`
    /// sets it on every `mirroir-mcp test` it spawns, whose working directory
    /// is the runner's scratch workspace, where no cwd-relative path resolves.
    public static let skillsCheckoutVariable = "MIRROIR_SKILLS"

    /// The mirroir-skills checkouts the pattern loaders read, in resolution
    /// order: `$MIRROIR_SKILLS` when set, then the home skill directory. A
    /// project folder or a `mirroir-skills` beside it is never read: an APP.md
    /// there can make the explorer tap a control (Pocket M2).
    public static var skillsCheckouts: [String] {
        let environment = ProcessInfo.processInfo.environment[skillsCheckoutVariable]
            .flatMap { $0.isEmpty ? nil : $0 }
        return [environment].compactMap { $0 } + skillDirs
    }

    /// The agent profile directory: the home folder's only. A project's profile
    /// could run a command or send the API key to another host (Pocket M2).
    public static var agentDirs: [String] {
        [globalConfigDir + "/agents"]
    }

    /// The prompt directory: the home folder's only (Pocket M2).
    public static var promptDirs: [String] {
        [globalConfigDir + "/prompts"]
    }

    /// Upstream's options that exposed every tool regardless of the config.
    /// Pocket refuses them in every mode: a tool is opened only by the allow list.
    public static let skipPermissionsOptions: Set<String> = ["--dangerously-skip-permissions", "--yolo"]

    /// Why a command line with one of `skipPermissionsOptions` is refused.
    public static func skipPermissionsRefusal(_ option: String) -> String {
        "'\(option)' is not accepted: Pocket has no switch that opens every tool. "
            + "List the tools to open in the allow list in \(configPath)"
    }
}

private extension Dictionary where Key == String {
    /// Case-insensitive subscript lookup. Used so `perApp["Banking"]` matches
    /// `perApp["banking"]` in the JSON config.
    subscript(caseInsensitive key: String) -> Value? {
        let lower = key.lowercased()
        return first(where: { $0.key.lowercased() == lower })?.value
    }
}
