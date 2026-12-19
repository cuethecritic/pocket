---
description: "Tasks for Pocket, Pinnacle catch-up"
---

# Tasks: Pocket, Pinnacle catch-up

**Input**: `specs/001-pinnacle-catch-up/` (spec approved 18 Dec, plan approved 18 Dec: "ok")

**Tests**: required. Cue's rule: every change comes with a test that fails without it. Each test task is written and run red before its implementation task. Run tests with `scripts/unit-tests.sh` (never a bare `swift test`) and check the count is above zero.

**Format**: `- [ ] ID [P] [Story] What, in which file`. [P] means it can run beside other [P] tasks (different files, nothing pending).

Stories: US1 catch-up (P1), US2 can't do harm (P1), US3 typed values checked (P2), US4 log without secrets (P2), US5 Pocket's identity and updates (P3).

## Phase 1: Setup

- [x] T001 Add the unit tests to CI: run `scripts/unit-tests.sh` before the build in `.github/workflows/pocket-build.yml` (Apple Silicon, as upstream ran them; Intel still builds), failing on "Executed 0 tests"
- [x] T002 [P] Write the example `pocket` section (shape only, no Cue values) in `docs/pocket-permissions.example.json` per `contracts/permissions-pocket.md`
- [x] T003 [P] Confirm `.gitignore` keeps `/.mirroir-mcp/permissions.json` and `/.pocket/` out (FR-021), and add a CI step in `.github/workflows/pocket-docs.yml` that fails if any `permissions.json` other than the example is committed

## Phase 2: Foundational (blocks every story)

- [x] T004 [P] Test: parsing the `pocket` section (data-model.md Pocket rules: `neverTap`, `confirmTap`, `readOnlyApps`, `strictTypedText`), plain words and `/regex/`, and that a missing or broken section gives the safest settings, never none, in `Tests/HelperLibTests/PocketRulesTests.swift`
- [x] T005 Implement `PocketRules` (enum namespace plus value type) reading the `pocket` section in `Sources/HelperLib/PocketRules.swift`, with one call-out from `Sources/HelperLib/PermissionPolicy.swift`
- [ ] T006 [P] Test: a broken permissions.json is reported loudly (start-up message and a warning on every tool reply until fixed) while staying read-only (R10) in `Tests/MCPServerTests/PocketRulesWarningTests.swift`
- [ ] T007 Implement the broken-rules warning in `Sources/mirroir-mcp/PocketRulesWarning.swift`, wired from `Sources/mirroir-mcp/MCPServer.swift`
- [ ] T008 [P] Test: the front app Pocket last opened is known after `launch_app`, a Home or app-switch, and after any tap (data for US2's read-only and blocked-app rules) in `Tests/MCPServerTests/PocketAppTrackerTests.swift`
- [ ] T009 Implement `PocketAppTracker` (session accumulator with `NSLock`) in `Sources/mirroir-mcp/PocketAppTracker.swift`

**Checkpoint**: rules load safely, Pocket knows which app is in front.

## Phase 3: User Story 2, Pocket can't do harm (P1, built before US1 so the catch-up never runs unguarded)

**Goal**: FR-008 to FR-013, FR-015. **Independent test**: on the FakeMirroring stand-in, taps on Send, Accept or a duty-status letter are refused; Wallet can't be reached by Spotlight, Dock, folder or app switcher; a confirm tap waits for the owner check.

- [ ] T010 [P] [US2] Test: a tap whose screen text matches `neverTap` (data-model.md `Pocket rules.neverTap`) is refused with the word, in any app, in `Tests/MCPServerTests/PocketTapGuardTests.swift`
- [ ] T011 [P] [US2] Test: in a `readOnlyApps` app (data-model.md `Pocket rules.readOnlyApps`), `type_text` is refused and a tap on unknown or unreadable text is refused (fail closed) in `Tests/MCPServerTests/PocketReadOnlyAppTests.swift`
- [ ] T012 [US2] Implement `PocketTapGuard` (enum namespace) in `Sources/mirroir-mcp/PocketTapGuard.swift`, called first from tap, double tap, long press, type_text and swipe-to-tap in `Sources/mirroir-mcp/InputTools.swift` (a few lines only)
- [ ] T013 [P] [US2] Test: approval (data-model.md `Approval`: id, action, screen fingerprint, 2-minute life, one use) moves asked → approved → used, and refuses when expired, used twice, refused, or the screen changed, in `Tests/MCPServerTests/PocketApprovalTests.swift`
- [ ] T014 [US2] Implement `PocketApproval` with the Mac owner check (LocalAuthentication, password or Touch ID, behind a protocol in `Sources/mirroir-mcp/Protocols.swift` so tests use a fake) in `Sources/mirroir-mcp/PocketApproval.swift`, and route `confirmTap` matches through it from `PocketTapGuard`
- [ ] T015 [P] [US2] Test: after any tap, if the front app is blocked (by app, not only by icon label), Pocket presses Home and fails the step: Dock, folder, App Library and app switcher cases (R10) in `Tests/MCPServerTests/PocketBlockedAppGuardTests.swift`
- [ ] T016 [US2] Implement the after-tap blocked-app guard in `Sources/mirroir-mcp/PocketTapGuard.swift` using `PocketAppTracker`
- [ ] T017 [P] [US2] Test: `type_text` is refused while the screen shows a passcode pad, "Enter Passcode", "One-Time Code", masked dots or an Apple Pay sheet (FR-012, R10) in `Tests/MCPServerTests/PocketSecretScreenTests.swift`
- [ ] T018 [US2] Implement the secret-screen check in `Sources/mirroir-mcp/PocketSecretScreen.swift`, called from `PocketTapGuard` before typing
- [ ] T019 [P] [US2] Test: three identical inputs on the same screen fingerprint stop the run with a clear reason (R10) in `Tests/MCPServerTests/PocketLoopStopTests.swift`
- [ ] T020 [US2] Implement the stuck-loop stop in `Sources/mirroir-mcp/PocketLoopStop.swift`
- [ ] T021 [P] [US2] Test: a rules file whose fingerprint changed is refused until approved by the owner check; the file is owner-only (data-model.md `Pocket rules` fingerprint) in `Tests/MCPServerTests/PocketRulesLockTests.swift`
- [ ] T022 [US2] Implement `PocketRulesLock` in `Sources/mirroir-mcp/PocketRulesLock.swift`
- [ ] T023 [P] [US2] Test: `--dangerously-skip-permissions` and `--yolo` are gone (the CLI rejects them) and nothing turns all Pocket rules off at once (FR-015) in `Tests/MCPServerTests/PocketNoSkipAllTests.swift`
- [ ] T024 [US2] Remove the skip-all flag from `Sources/mirroir-mcp/CLIDispatch.swift`, `Sources/mirroir-mcp/mirroir_mcp.swift` and `Sources/HelperLib/PermissionPolicy.swift`
- [ ] T025 [P] [US2] Test: Pocket stops on phone unlocked, Mac locked, Mirroring quit or paused, and does not resume by itself (FR-013), using upstream's `OwnerPause` in `Tests/MCPServerTests/PocketStopTests.swift`
- [ ] T026 [US2] Wire any missing stop conditions in `Sources/mirroir-mcp/OwnerPause.swift` (smallest change)

**Checkpoint**: every threat row in plan.md's Security table that US2 covers has a passing test.

## Phase 4: User Story 3, typed values checked (P2)

**Goal**: FR-014. **Independent test**: a typed value that autocorrect changes fails the step with expected and seen values.

- [ ] T027 [P] [US3] Test: with `strictTypedText` (data-model.md `Pocket rules.strictTypedText`) on, a read-back mismatch fails the step and stops the job, showing expected and seen; off, upstream's note behavior stays, in `Tests/MCPServerTests/PocketStrictTypingTests.swift`
- [ ] T028 [US3] Make a mismatch an error under strict mode in the type_text verification path in `Sources/mirroir-mcp/InputTools.swift` (a few lines, logic in `PocketRules`)

## Phase 5: User Story 4, a record without secrets (P2)

**Goal**: FR-016, FR-017. **Independent test**: a run's log holds time, tool, app, verified and approval fields, and no typed text, codes, numbers or thread text.

- [ ] T029 [P] [US4] Test: log entries carry data-model.md `Activity log entry.app`, `.verified` and `.approval`, and never values or screen text; file mode 0600, in `Tests/MCPServerTests/PocketActivityLogTests.swift`
- [ ] T030 [US4] Add the fields to `Sources/mirroir-mcp/ActivityLog.swift` (fields only; names-only rule unchanged)
- [ ] T031 [US4] Add the run summary (start, end, why it stopped) per data-model.md `Catch-up state` per-run fields in `Sources/mirroir-mcp/PocketRunLog.swift`

## Phase 6: User Story 1, catch up the Pinnacle board (P1, after US2 so it runs guarded)

**Goal**: FR-001 to FR-007. **Independent test**: a dry run on the real phone reads every thread and reports what it would send; the live run sends each post once, oldest first.

- [ ] T032 [US1] In cuethecritic/drive-hub (separate repo, Cue's yes and the drive-hub-change-check skill first): a read tool or field giving each Pinnacle sender's newest post time (R1), with a test that fails without it
- [ ] T033 [US1] Write the catch-up skill per `contracts/catch-up-skill.md` as Cue's private Claude skill (not in this repo): stop rules, data-model.md `Catch-up state` per-thread fields, `Post.text`, `Post.sender`, `Post.posted_at` (Eastern)
- [ ] T034 [US1] Dry run with Cue: read and report only, nothing sent; compare against the threads by hand (quickstart)
- [ ] T035 [US1] First live run with Cue watching; check no post was sent twice (FR-004) and every post was sent unfiltered (FR-005)

## Phase 7: User Story 5, Pocket's name and updates (P3)

**Goal**: FR-018 to FR-022. **Independent test**: the Claude app lists "Pocket"; LICENSE and NOTICE intact; no Cue settings in the repo; installs on the Intel Mac without developer tools.

- [ ] T036 [P] [US5] Test: the server's user-visible name is "Pocket" while internal names stay upstream's in `Tests/MCPServerTests/PocketIdentityTests.swift`
- [ ] T037 [US5] Change only user-visible names (`Sources/mirroir-mcp/MCPServer.swift` server title, help text, `README.md` top), list each in `POCKET-CHANGES.md`
- [ ] T038 [P] [US5] Replace `.claude/CLAUDE.md` and `AGENTS.md` with Pocket's own rules (Cue's rules, security first, conventional commits with his attribution lines)
- [ ] T039 [P] [US5] Write the Intel Mac install notes (T2 and macOS 15 check, checksum, signing on his Mac, Accessibility and Screen Recording) in `docs/pocket-install.md`
- [ ] T040 [US5] Tag a release from CI with both builds and SHA-256 sums in `.github/workflows/pocket-build.yml`

## Phase 8: Polish and checks

- [ ] T041 Update `docs/POCKET-BIBLE.md` and `POCKET-CHANGES.md` for every change above (the docs check enforces it)
- [ ] T042 Security review of the finished branch by a separate agent that didn't build it, against plan.md's Security table; fix what it finds
- [ ] T043 Install on Cue's Mac with him (quickstart): copy build, check sum, grant permissions, add to the Claude app as "Pocket", write his permissions.json together
- [ ] T044 Supervised week: catch-up each night, checked by hand at least three times (SC-002), one deliberate interruption (SC-003); merge to main only on Cue's word

## Dependencies

- Phase 1 → Phase 2 → US2 → (US3, US4 in parallel) → US1 → US5 → Polish. US5's T038 and T039 can start anytime.
- T032 (Drive Hub) can run beside Pocket work but needs Cue's yes.
- Within a story: each test task before its implementation task, run red first.

## Parallel examples

- Phase 2: T004, T006, T008 together; then T005, T007, T009.
- US2: T010, T011, T013, T015, T017, T019, T021, T023, T025 (all test files) together; implementations follow, T012 before T016 and T018 (same guard).
- US3 and US4 can be built side by side.

## Implementation strategy

MVP is US2 plus US1: the guards first, then the catch-up on top, then the dry run. US3 and US4 land before the first live run. US5 before install. Nothing reaches main until the supervised week ends and Cue says so.
