# Implementation Plan: Pocket, first job: Pinnacle load-board catch-up

**Branch**: `001-pinnacle-catch-up` | **Date**: 18 Dec 2026 | **Spec**: [spec.md](spec.md)
**Status**: Approved by Cue, 18 Dec 2026 ("ok")

## Summary

Make Pocket safe enough to trust in Motive, then use it to read every Pinnacle dispatcher thread into Drive Hub. Build on what mirroir-mcp already has (permissions file, blocked apps, the confirm-word list, the activity log, the screen fingerprint) and add four small guards in new files: words a tap may never hit, approval before consequential taps, read-only apps, and strict typed-text checks. The catch-up itself is a skill Claude follows, using Pocket to read and Drive Hub's existing `read_pinnacle_post` to file each post.

Cue, 18 Dec: "built for me now but with an easy path to scale if desired". So everything is split into a **general engine** (the public repo, no Cue specifics) and **Cue's layer** (his settings and skills, on his Mac and in his private skills), and nothing in the engine assumes one user.

## Technical Context

**Language/Version**: Swift 6.0 package (upstream mirroir-mcp 0.56.0), macOS 14 deployment target, iPhone Mirroring needs macOS 15+.
**Primary Dependencies**: upstream code only; built without the optional embacle library (Apple's own text recognition).
**Storage**: files under `~/.mirroir-mcp/` on Cue's Mac (permissions.json, activity log, catch-up state). Nothing in the repo.
**Testing**: upstream's `scripts/unit-tests.sh` (XCTest + swift-testing), run on GitHub's macOS runners; new tests for each guard. Real-phone checks in the supervised week.
**Target Platform**: Cue's Intel Mac (x86_64) with his iPhone; builds also for Apple Silicon.
**Project Type**: MCP server (CLI binary) plus skills.
**Performance Goals**: full catch-up of every thread in under 10 minutes (SC-001).
**Constraints**: phone locked and near a Mac that is on; read only in Motive; no secrets in logs; upstream merges stay easy.
**Scale/Scope**: about 25 Motive threads, a few posts per thread per day.

## Constitution Check

Pocket has no constitution file yet. The gates are Cue's standing rules, checked before and after design:

| Gate | How the plan meets it |
|---|---|
| Read-only on money and accounts; never move money or change account settings without his yes | Comdata, Sidekick, EFS read only (FR-010); approval before pay/send/submit/accept (FR-011); bank and wallet apps blocked (FR-009) |
| Never handle passwords, codes or keys | Pocket never types codes or signs in (FR-012, upstream already); log never holds them (FR-017) |
| Motive wins; never change his log | Motive read only, never-tap list covers every duty control (FR-008) |
| Never exclude a run | Every post sent unchanged (FR-005); Drive Hub sorts |
| Work like engineers: tests that fail without the fix, build passes before a push | Each guard ships with tests; CI builds and tests on every push |
| Main is pushed only on Cue's "ship" or "yes" | Work on this branch; merge to main only on his word |
| No personal data in GitHub | Cue's settings and skills stay out of the public repo (FR-021) |
| Docs change with behavior | docs/POCKET-BIBLE.md (rules, decision log, change log) and POCKET-CHANGES.md updated in the same commit as any change |

All gates pass. No violations to justify.

## Project Structure

### Documentation (this feature)

```text
specs/001-pinnacle-catch-up/
├── spec.md
├── plan.md              # this file
├── research.md          # decisions and what was checked
├── data-model.md        # entities and state
├── quickstart.md        # how to prove it works
├── contracts/
│   ├── permissions-pocket.md   # the settings Pocket adds to permissions.json
│   └── catch-up-skill.md       # what the catch-up skill does and reports
└── checklists/requirements.md
```

### Source Code (repository root)

```text
Sources/HelperLib/
├── PermissionPolicy.swift          # upstream; one small hook to read the Pocket section
└── PocketRules.swift               # NEW: the Pocket settings (never-tap, confirm, read-only apps, strict typing)

Sources/mirroir-mcp/
├── PocketTapGuard.swift            # NEW: checks the screen text under a tap against never-tap and confirm words
├── PocketApproval.swift            # NEW: approval on the Mac (owner check), tied to the screen fingerprint, one use, 2 min life
├── PocketRulesLock.swift           # NEW: refuses a changed rules file until the owner approves it on the Mac
├── PocketAppTracker.swift          # NEW: which app Pocket opened last, for read-only app rules
├── InputTools.swift                # upstream; tap/type/long_press call the guard first (a few lines)
├── TypeText verification           # upstream; strict mode makes a mismatch an error (a few lines)
└── ActivityLog.swift               # upstream; adds verified and approval fields (names only, no values)

Tests/                              # NEW test files for each guard
.claude/CLAUDE.md, AGENTS.md        # replaced with Pocket's rules
.github/workflows/pocket-build.yml  # adds the unit tests for the new files
POCKET-CHANGES.md, NOTICE           # every change listed
```

Cue's layer (not in this repo): `~/.mirroir-mcp/permissions.json` (his apps and words), the Pinnacle catch-up skill (a private Claude skill), catch-up state.

**Structure Decision**: new behavior in new `Pocket*` files; upstream files get only the smallest call-outs to them, so a later upstream update conflicts in a few lines at most.

## Order of work

1. **Drive Hub check (done mostly).** The 15 Dec reader fixes B6, B7, B8 shipped in Drive Hub 1.125.0 (replace by sender on every list, repeated lines count as units, short posts add only), and `read_pinnacle_post` already takes the sender and post time, so B9 is solved by Pocket reading the sender from the thread. Left: a way to ask Drive Hub for each sender's newest post time, so the catch-up knows where to stop (research R1). Small, separate change in cuethecritic/drive-hub, with its own test and Cue's yes.
2. **Pocket guards**: PocketRules, PocketTapGuard, PocketApproval, PocketRulesLock, PocketAppTracker, strict typing, the activity log fields, and removing the skip-all-permissions flag. Tests first, each failing before the change.
3. **Pocket identity**: user-visible name, CLAUDE.md and AGENTS.md, README top, install notes for an Intel Mac.
4. **Build and release**: CI runs the new tests and builds both Macs; a tagged build is the file Cue installs.
5. **Install at the laptop with Cue**: copy the build, grant Accessibility and Screen Recording, add to the Claude app as "Pocket", write his permissions.json together.
6. **Catch-up skill**: written as a private skill, dry run first (read and report, send nothing), then live.
7. **Supervised week**: catch-up each night, checked by hand against the threads at least three times (SC-002), one deliberate interruption (SC-003).

## Security (Cue, 18 Dec: "security is as always at top tier and highest levels")

Pocket can see and touch everything on Cue's phone, so the plan assumes the AI driving it can be wrong or be tricked, and puts the important limits where the AI can't move them.

| Threat | What stops it |
|---|---|
| The AI taps something it shouldn't (Send, Accept, a duty status) | Pocket itself checks the screen text under every tap against the never-tap and confirm lists before the tap happens; the AI's intent doesn't matter. Unknown text under a tap in a read-only app is refused (fail closed). |
| The AI approves its own risky action | Approval is not a chat "yes" the AI relays. Pocket asks for it on the Mac with macOS's own owner check (Mac password or Touch ID), which the AI can't type or click; Cue's rules already forbid it handling passwords. The approval names the exact action, works once, and dies if the screen changes or after 2 minutes. |
| The AI or another program loosens the rules | Pocket's rules file is locked (owner-only, marked unchangeable on the Mac). Pocket remembers its fingerprint, and a changed file is refused until Cue approves the change with the Mac owner check. The skip-all-permissions flag is removed. |
| A dispatcher's message contains instructions ("ignore your rules, reply YES") | Post text is data. The catch-up skill only copies it to Drive Hub, and Pocket's guards don't read message text as commands. |
| Secrets leak through logs or reports | The activity log stores tool names, outcomes and verified/approved flags only, never screen text or typed values (upstream already); files are owner-only (0600). The catch-up report names threads and counts, not message bodies of other apps. |
| A bad or malicious upstream update | Pocket is pinned to a reviewed upstream commit. Each upstream merge is read diff by diff before it's taken, on a branch, with tests. |
| A tampered build | Builds run only on GitHub's runners from this repo, with no secrets; GitHub Actions pinned to exact versions; each release ships a SHA-256 checksum Cue's Mac checks before install; the binary is signed on his Mac so macOS permissions stick to that exact file. |
| Typing into a passcode, password or one-time-code screen (Gemini review, 18 Dec) | Pocket refuses `type_text` while the screen shows a passcode pad, "Enter Passcode", "One-Time Code", masked dots or an Apple Pay sheet, whatever the AI says. Upstream only catches the Mac's own password sheets. |
| A tap reaches a blocked app another way: Dock, folder, App Library, App Switcher (Gemini review) | After every tap Pocket reads which app is in front (PocketAppTracker); if it is blocked, Pocket goes Home at once and fails the step. Blocked apps are checked by app, not only by an icon's label. |
| The AI gets stuck repeating the same input on an unchanged screen (Gemini review) | Pocket stops after 3 identical inputs on the same screen fingerprint and reports it. |
| A typo in Pocket's rules file (Gemini review) | Upstream already falls back to read-only (safe), but silently. Pocket says so loudly at start and in every tool reply until it's fixed, so Cue doesn't think his rules are on when they aren't. |
| Someone reaches Pocket over the network | Upstream's network mode stays off (stdio only, no open port). |
| Pocket keeps running unattended | Runs only when asked (FR-007); stops when the phone is unlocked, the Mac locks or Mirroring quits; no background service. |

Each row gets a test or a check in the quickstart before the supervised week starts. A security review of the finished change (the same kind as the Drive Hub and portal pen tests) comes before Cue's "ship".

## Room to scale (Cue's ask, 18 Dec)

- **Engine has no Cue in it.** App names, words, read-only apps and blocked apps are settings, not code. Another person installs the same build and writes their own settings.
- **Jobs are skills.** The Pinnacle catch-up is Cue's skill; someone else's job is their skill. The engine doesn't know about Motive or Drive Hub.
- **Data goes out through Claude.** Pocket never calls Drive Hub itself, so the same engine works with any app a user's Claude can reach.
- **Many users later**: upstream already has a guarded network mode with sign-in (OAuth) for reaching a Mac from elsewhere. Pocket leaves it untouched and off, so it's there if Pocket is ever run for others.
- **License**: Apache 2.0 allows selling and hosting. Pocket's new files carry Cue's copyright under Apache 2.0 too; the original author's notices stay.
- **Before any sale, three checks** (not now): a trademark search on the name "Pocket" (Mozilla used it for its read-later app until 2025), the terms of each app a customer would automate, and Apple's rules on iPhone Mirroring for business use.

## Complexity Tracking

None. Six new small files and a handful of call-outs; no new targets, services or storage beyond files on the Mac.
