# Changes from mirroir-mcp

Pocket started as an unmodified copy of mirroir-mcp (commit 7bf9ed0, version 0.56.0, 18 Dec 2026).
Every change made since is listed here, newest first.

| Date | Change |
|---|---|
| 23 Dec 2026 | Minor fixes. m1: BlockedAppTapGuard.refusedTopHit refuses an unreadable top result. m2: launcherRefusal (App Library, Notification Center, Shortcuts) and an App Launchers section in system-phrases.md. m3: DebugLog.appendToFile creates 0600 and narrows. m4: removed .claude/settings.json and the .claude/agents and .claude/skills links; AGENTS.md rewritten for Pocket. m5: pocket-build.yml actions pinned to commits. |
| 22 Dec 2026 | M1 to M4 (branch pocket-majors). M1: NotificationTools.swift checks the banner's app (registerNotificationTools takes the policy). M2: PermissionPolicy.loadConfig narrows by a project file (new PermissionConfigNarrowing.swift); EnvConfigSettingsFile.swift, TargetConfig.swift, skillDirs, agentDirs, promptDirs, skillsCheckouts, ComponentLoader and RecipeLoader read the home folder only; pocket-build.yml sets MIRROIR_SKILLS. M3: README, docs/install.md, docs/onboarding.md, new docs/install-pocket.md, npm/README.md, get-mirroir.sh, UpdateCommand.swift. M4: AgentInstruction.outsideData appended to every reply in MCPServer.swift. |
| 22 Dec 2026 | pocket-build.yml runs the unit tests on the Intel runner (macos-15-intel), like Cue's own Mac: GitHub's Apple Silicon runners dropped every queued job after 15 minutes that night ("capacity constraints"). |
| 22 Dec 2026 | Blockers B1 to B4 (branch pocket-blockers). B1: CLIDispatch refuses --dangerously-skip-permissions and --yolo; mirroir_mcp.swift and ServeCommand.swift no longer pass a skip switch; scripts/ci helpers use a throwaway allow-all home. B2: new NeverTapGuard.swift; BlockedAppTapGuard.swift reads the screen before every tap and checks never-tap and ask-first words; PermissionPolicy.swift gains defaultNeverTapWords, lookOnlyApps, askFirst; GenerateSkillHandlers.swift adds the words to the explorer's skip list. B3: new FrontAppTracker.swift and LookOnlyGuard.swift, hooked into MCPServer.swift and InlineStepRunner.swift. B4: new SecretScreenGuard.swift and a Secret Entry section in system-phrases.md; keyInputRefusal (was returnRefusal) reads the screen before every key. Docs: permissions, security, cli, troubleshooting, testing. |
| 22 Dec 2026 | Tests run in CI and all pass at their cause (Cue: "ok"): removed Tests/MCPServerTests/ReleaseWorkflowOrderTests.swift, which checks upstream's release.yml that Pocket deleted; the community skills repo the tests read is pinned to 5224353 (16 Dec 2026, the last commit before the import) and also linked at .mirroir-mcp/skills, where SkillFileTests looks; the Pebble test authority is installed with scripts/ci/install-pebble.sh so ACMEPebbleIssuanceTests runs. |
| 20 Dec 2026 | pocket-build.yml runs scripts/unit-tests.sh on every push before the release build. |
| 20 Dec 2026 | Added docs/POCKET-BIBLE.md: the working manual, with the security table from the 19 Dec review and the order of work. No code changed. |
| 18 Dec 2026 | Removed mirroir-mcp's GitHub automation (all 13 workflows, Dependabot, funding link): they publish releases, need the maintainer's secrets, and Dependabot opened 7 update requests and 42 runs on the first push. Added one workflow, pocket-build.yml, that only builds the release binary on Intel (macos-15-intel) and Apple Silicon (macos-15) runners and keeps it as a download. Builds without the optional embacle library, so Apple's own OCR is used. |
| 18 Dec 2026 | Imported mirroir-mcp unchanged, added NOTICE and this file. Next: rename to Pocket, build for Intel Macs. |

## Rules for this repo
- This repo is public. Personal settings (permissions.json, blocked apps, account names) live only on Cue's Mac in ~/.mirroir-mcp, never here.
- Keep LICENSE and the original copyright notices. Mark changed files.
