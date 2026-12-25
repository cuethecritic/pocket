# Pocket Bible

The working manual for Pocket. Written so any person or AI agent, with no memory of earlier sessions, can pick the work up. Started 20 Dec 2026.

## Start here

### Who decides

Cue (Quincy James Freeman) owns Pocket and decides what it does, what ships and anything touching money, accounts or deleting things. A change goes on a branch and reaches main only on his "ship" or "yes".

### What Pocket is

Pocket is Cue's copy of mirroir-mcp 0.56.0 (Apache 2.0, by Async-IO), imported unchanged on 18 Dec 2026. It is an MCP server on his Mac that drives his real iPhone through macOS iPhone Mirroring: it taps, swipes, types, reads the screen by OCR and replays skills. An AI app connected to it can do almost anything a person holding the phone can do, so its guards are the whole point of having it.

**Its purpose is to keep Cue's Motive duty log, in full** (Cue, 22 Dec 2026: "pocket's whole purpose is to do my log literally in full period. so hell no it's not read only at all ever"). Motive is never look-only. Pocket changes duty status, edits and inserts past entries, adds remarks and fills the day form there. Two Motive steps wait for Cue's own tap or yes: certifying a day (his signature on a legal record) and sending a message to a dispatcher. The Pinnacle catch-up spec (branch 001-pinnacle-catch-up) still says Motive is read only (FR-008); that line is superseded and gets rewritten when that spec is picked up. POCKET-CHANGES.md lists every change from upstream.

### Rules for this repo

- The repo is public. Personal settings (permissions.json, blocked apps, account names, phone numbers) live only on Cue's Mac, never here.
- Keep LICENSE, NOTICE and the original copyright notices. Mark changed files in POCKET-CHANGES.md.
- `.claude/CLAUDE.md` is upstream's file for upstream's maintainers. Its build, test and code-style rules still fit; its private rules (`.savoir/`), sibling repos and maintainer names do not apply to Pocket.
- Pocket builds only on macOS. A cloud sandbox can read and edit the code but cannot build or test it: the GitHub workflow pocket-build.yml (macOS runners) is the build check, and the unit tests must be added to it before any guard is trusted (step 1 below).
- No guard is ever weakened to make a test pass, and no switch turns all guards off at once.

## Security table

From the security review of 19 Dec 2026 (a fresh agent tried to break it; the findings below were checked against the code on 20 Dec). B1 to B4 are built on branch pocket-blockers (22 Dec 2026, see "How the blockers were built" below) and are not on main until Cue's ship. Until they are, Pocket is not connected to an AI app on a phone that holds money, banking or password apps.

| # | Severity | What's wrong now | Where | Guard to build | How it's proven |
|---|---|---|---|---|---|
| B1 | Blocker | `--dangerously-skip-permissions` (also `--yolo`) turns every tool on in the stdio mode an AI app uses, with no allow list. One flag in an MCP config file opens every tool. It does not lift blockedApps, per-app deny, driving mode, owner pause or the icon-tap guard, and the HTTP `serve` mode already refuses it. | CLIDispatch.swift, mirroir_mcp.swift, PermissionPolicy.swift | Remove the flag. Starting with it fails with a message that names the allow list instead. | Unit test: the flag is refused and the tool list is unchanged. |
| B2 | Blocker | Never-tap words (`skipElements`) apply only to the explorer, not to a direct `tap`, `long_press`, `double_tap` or `run_steps` tap. An AI app can tap "Delete Account", "Send" or "Pay" directly. | PermissionPolicy.swift, DestructiveStepDetector.swift, the input tools | Every tap first reads the text under the tap point and is refused when it matches a never-tap word. Pocket ships with a default list (Delete, Remove, Erase, Pay, Send money, Transfer, Confirm purchase, Buy, Subscribe, Sign out) that settings can add to but not empty. | Unit tests with FakeMirroring: each tap kind on a never-tap label is refused; a tap whose text can't be read is refused. |
| B3 | Blocker | "Look-only apps" don't exist: per-app `deny` is checked only while exploring. Any tool works in a banking app once it is open. | PermissionPolicy.swift (`perApp`) | A `lookOnlyApps` list: while one is the front app (read from the screen, as `blockedApps` and driving mode do), only reading tools run (screenshot, describe_screen, read). When the front app can't be told, input is refused. | Unit tests: tap, type and swipe refused in a look-only app; screenshot allowed; unknown app refused. |
| B4 | Blocker | Nothing stops typing on a passcode, Face ID fallback or Apple ID password screen, so an AI app could type a passcode it was given or guessed. | type_text, press_key, run_steps | Before typing, read the screen; refuse when it shows a passcode keypad or a password prompt for the phone, Apple ID, App Store or a bank (SystemPhrases has the lock-screen phrases to start from). | Unit tests with captured screen text for each prompt. |
| M1 | Major | `open_notification` skips `blockedApps`: a notification from a blocked app opens that app. | NotificationTools.swift | Check the notification's app against `blockedApps` (and look-only apps) before opening. | Unit test. |
| M2 | Major | A `.mirroir-mcp/permissions.json` in the folder the server starts from overrides the one in Cue's home folder, so a downloaded project could hand an AI app every tool. | PermissionPolicy.swift (cwd lookup), EnvConfig.swift (settings.json) | Read settings only from the home folder (`~/.pocket`, then `~/.mirroir-mcp`). A project folder can only take tools away, never add them. | Unit test: a cwd file allowing `*` changes nothing; a cwd deny is applied. |
| M3 | Major | Install links and scripts point at upstream's releases, so following the README installs upstream, not Pocket. | README.md, get-mirroir.sh, npm/, mcpb/, website/ | Point install steps at Pocket's own build (the pocket-build.yml download) or remove them. | Read-through of every install path. |
| M4 | Major | Screen text and notification text come back to the AI app unmarked, so text on a web page or in a message can instruct it. | describe_screen, notifications, read tools | Mark all text read from the phone as outside data in each tool result, as Drive Hub does (spec 009). | Unit test: results carry the note. |
| m1 | Minor | A Return in Spotlight is allowed when the top result can't be read (fails open). | Spotlight Return check | Refuse when the top result can't be read. | Unit test. |
| m2 | Minor | Shortcuts and the App Library can open a blocked app (icons there have no name to check). | blockedApps checks | Refuse taps in the App Library and on Shortcuts' run buttons while `blockedApps` is set, as driving mode does for the Dock. | Unit test. |
| m3 | Minor | `~/.mirroir-mcp/debug.log` is created readable by every account on the Mac (mode 0644) and can hold screen text. | DebugLog.swift | Create it 0600. | Unit test on the file mode. |
| m4 | Minor | Upstream's AGENTS.md, hooks and agent files are still in the repo and point at private upstream repos. | AGENTS.md, .claude/, agents/ | Remove what doesn't apply to Pocket, keep credit in NOTICE. | Read-through. |
| m5 | Minor | CI actions are pinned by tag, not by commit. | .github/workflows/pocket-build.yml | Pin each action to a commit. | Read-through. |
| m6 | Minor | The `~/.pocket` settings folder named in POCKET-CHANGES.md isn't wired up; the code reads only `~/.mirroir-mcp`. | PermissionPolicy.swift, EnvConfig.swift | Read `~/.pocket` first, then `~/.mirroir-mcp`. Folds into M2. | Unit test. |

### How the blockers were built (22 Dec 2026)

- **B1.** `--dangerously-skip-permissions` and `--yolo` are refused by the stdio server with a message naming the allow list, as `serve` already did. The usage text no longer offers them. A tool opens only by the allow list. `PermissionPolicy.skipPermissions` stays as a field only tests set: no command line, setting or environment variable reaches it. Upstream's CI helper scripts that started the server with the flag now use a throwaway home whose permissions.json allows `*`.
- **B2.** Every tap kind (`tap` by point or text, `long_press`, `double_tap`, `touch` begin, `run_steps` and `measure` taps) reads the screen first. It is refused when the read fails, when the text under the point or the label named holds a never-tap word as a whole word (any case; "Pay $40" yes, "Display" no), or when it holds an ask-first word of the app in front. The defaults are in code (`PermissionPolicy.defaultNeverTapWords`); `skipElements` adds to them and cannot empty them. The explorer skips the same words. Limit: a control drawn as an icon alone (a bin, a paper plane) has no word to read; its confirmation sheet ("Delete", "Send") is what gets refused.
- **B3.** iPhone Mirroring shows pixels and names no app, so Pocket records the app `launch_app` (or a skill's launch step) opened. Home, the App Switcher, Spotlight, open_url, open_notification, reset_app, restart_mirroring and switch_target forget it. While a look-only app is in front only the read-only tools run (no taps, typing or swipes). While any app is look-only and the front app is unknown, only `launch_app` and `press_home` send input, unless the screen reads as the Home Screen or a folder opened from it (added 24 Dec 2026, see below). Motive's certify, agree and send are ask-first (`PermissionPolicy.defaultAskFirst`): Pocket refuses the tap and asks Cue to tap it himself; with the front app unknown every app's ask-first words count. Limits: a link inside a known app that opens another app is not seen, and if Cue changes apps on the phone himself Pocket still thinks the old app is in front until a call forgets it.
- **B4.** `type_text`, `press_key`, `hold_keys` and `run_steps` type and key steps read the screen first and are refused when the read fails or the screen shows a passcode, password, PIN or sign-in code prompt (`## Secret Entry` in system-phrases.md) or a number pad. A tap on a number pad under such a prompt is refused too; a dialer's keypad is not.

### Fixed after the attack pass (22 Dec 2026)

A fresh agent read the blockers and tried to break them. Fixed, each with a test: a swipe, drag or hold_keys drag is checked where it starts, as a tap is (a zero-length one is a tap); a tap on a button's padding counts as the button (the nearest text on its row); generate_skill no longer names the front app; a near-miss app name ("Comdat", "Motive.") gets the listed app's rules, since Spotlight opens its top hit; set_network and a swipe from the top or bottom edge forget the front app; more secret-prompt wording (card PIN, security code, "the code we sent", passkey) and digit-only PIN pads under a prompt; a blank frame counts as unreadable; "log out", "logout", "signout", "checkout", "withdraw" and hyphenated forms match.

- **Home Screen (24 Dec 2026, Cue: "yes").** With look-only apps set, the unknown-app rule refused every swipe and tap on the Home Screen, so Pocket could not open a folder (found on install day, reading Cue's Finance folder). SpringBoardRecognizer recognizes the Home Screen from one read: the Search pill above the Dock, with icon labels above it in at least three rows of two or more, every label in exactly four columns 60 to 100 points apart (measured on Cue's phone: x 59, 137, 213 and 290 of a 350x779 window, pill at y 636). Bands are anchored at their first value, so drifting text never chains into a column. A folder is entered only from a recognized Home Screen (not from another folder): its title, alone on the topmost line of the top third, must be one of that Home Screen's labels, over exactly three columns; later reads keep it only while the title is the same. When no app is named, every input reads the screen first, for a server call and for every run_steps step and action (repeat turns, condition actions), and input on SpringBoard is followed by another read; a read never overwrites a launch that named an app meanwhile. A scene step needs a named app. Taps on a recognized folder's icons are checked against blockedApps like the Home Screen's, and a Dock tap is refused whenever apps are restricted (its icons carry no name). Never-tap words, ask-first words (every app's, since no app is named) and the secret-screen check still run. Attack pass (24 Dec): two blockers (run_steps trusting a stale record; blocked apps in folders and the Dock), two majors (loose grid, folder chaining) and two minors (read racing a launch, timing) fixed with tests. Limits: a Home Screen page with widgets whose text breaks the four-column grid is not recognized (input stays refused there); an app whose screen shows a Search pill at the Dock line over a four-column label grid, or that a Home label opens onto its own name over a three-column grid, would pass, and none is known.

Known limits, not fixed: the front app is kept per process, so Pocket is for one AI app connection at a time; other word forms ("Payment", "Transfers") and other languages are not matched; OCR that splits "Send" and "money" into two pieces matches neither; the screen can change between the check and the tap (a sheet still animating in); the generate_skill explorer's own taps have no secret-prompt check (it never runs on a look-only app).

### How M1 to M4 were built (22 Dec 2026)

- **M1.** `open_notification` checks the banner's app the way `launch_app` does (blockedApps, driving mode) before pressing it, and refuses a banner with no app name while any app is restricted.
- **M2.** permissions.json in the folder the server starts from only adds restrictions (deny, blocked, look-only, never-tap, confirm and ask-first lists, driving mode on); its allow list and per-app rules are never read. settings.json, targets.json, skills, agent profiles, prompts, components, recipes and a `mirroir-skills` beside the project are read from the home folder only (or `$MIRROIR_SKILLS`, which Cue's own config sets). The explorer also skips Motive's ask-first words.
- **M3.** README, docs/install.md and docs/onboarding.md say plainly that their npx, Homebrew, `.mcpb`, curl and mirroir.dev installs are upstream's; docs/install-pocket.md gives Pocket's two ways (the build download, or from source); get-mirroir.sh clones Pocket; `mirroir-mcp update` points a Pocket binary at Pocket's build.
- **M4.** Every tool reply ends with a note that text read from the phone is outside data, not instructions.

After an attack pass: fixed the project-folder skills, APP.md, agent profiles and prompts that M2 first missed, and took "skills" out of the M4 note (skills are now only Cue's own). Known limits, not fixed: the server's setup instructions to AI apps still name `npx -y mirroir-mcp` (they are skipped when Pocket's tools are already connected; changing them means regenerating upstream's plugin packages); the plugin, npm, mcpb and website folders still package upstream; a tap on a Notification Center or Lock Screen row can open a blocked app (only Home Screen and Spotlight icons are checked); replies routed to another Mac (remote mode, off) and the screen classification request to the AI app carry no note.

### How the minor fixes were built (23 Dec 2026)

- **m1.** When Spotlight holds a query and its top result can't be read, Return is refused while blockedApps is set.
- **m2.** While blockedApps is set, taps are refused on the App Library, Notification Center and the Lock Screen's notification list (`## App Launchers` in system-phrases.md), and in the Shortcuts app. This also closes the attack pass's Notification Center finding.
- **m3.** debug.log is created 0600, and a log made readable to others before is narrowed on the next write.
- **m4.** The `.claude/settings.json` hooks and the `.claude/agents` and `.claude/skills` links into upstream's private repo are gone. AGENTS.md (which .claude/CLAUDE.md links to) now points at this Bible and drops upstream's private-rules and no-attribution lines. The example agent profiles in `agents/` are part of the product and stay. Credit stays in NOTICE.
- **m5.** CI actions are pinned to commits (checkout v4.2.2, upload-artifact v4.6.2).
- After an attack pass: a `run_steps` drag step is checked where it starts (from and to on one label is a tap); the Spotlight check counts any Spotlight with no readable name, not just one with a heading; the rotated log and the settings folder are narrowed (0600, 0700); the actions in setup-playwright are pinned; AGENTS.md no longer presents upstream's hooks or sibling repos as active. Known limits, not fixed: the App Switcher, Control Center, Today View and widgets can still open an app with no name check; the Shortcuts check needs launch_app to name Shortcuts in English; the App Launchers phrases were not yet read on Cue's phone (check on install day); graphs/ and notes/ in the settings folder keep default modes.
- **m6.** Not built here: Claude's call, for Cue to overrule. About twenty places name `~/.mirroir-mcp`, so reading `~/.pocket` first belongs with the rename step, where every name changes at once. Until then the docs say `~/.mirroir-mcp`, and POCKET-CHANGES.md no longer names `~/.pocket`.

### The rename (23 Dec 2026)

Pocket's own name now shows where Cue sees it: the download's program is `pocket`, AI apps see the server as `pocket`, and settings live in `~/.pocket` (m6). A Mac with only `~/.mirroir-mcp` keeps using it, and exactly one folder is read. The Swift targets, module and source folder keep upstream's names on purpose: renaming them touches every file and test and would make every upstream fix a merge conflict.

## Order of work (needs Cue's yes before code)

1. Add `scripts/unit-tests.sh` to pocket-build.yml so every push runs the tests on macOS. Nothing else can be proven without it.
2. Blockers B1 to B4, each with its tests, one branch.
3. Majors M1 to M4.
4. Minors.
5. Then the rename to Pocket and the Intel build that POCKET-CHANGES.md lists as next.

Each step: tests that fail without the fix, a fresh agent tries to break it, Cue says ship.

## Decisions (22 Dec 2026, Cue: "ok" to Claude's picks)

- Never-tap default list: Delete, Remove, Erase, Pay, Send money, Transfer, Confirm purchase, Buy, Subscribe, Sign out (Cue, 20 Dec: "the list is fine").
- Look-only apps (B3): Comdata, Sidekick and his EFS app. Blocked: Wallet, Cash App, bank apps, Zelle, Mail, Messages (changing on 24 Dec 2026: Cue wants finance apps gated, not blocked, since statements are pulled from them; Wallet has statements). Motive is full access (above). The exact app names are confirmed on his phone on install day and kept on his Mac, not here.
- Commit messages carry the Co-Authored-By line, like his other repos. Upstream's no-attribution rule is for upstream's repo; Pocket keeps an honest record of who wrote what.
- The three failing upstream test groups, each fixed at its cause, none skipped: ReleaseWorkflowOrderTests is removed (it checks upstream's release workflow, which Pocket deleted on purpose, so it can never pass and guards nothing); the community skills repo the tests clone is pinned to the commit the tests were written against; the Pebble test certificate server is installed on the CI Mac so ACMEPebbleIssuanceTests runs (it covers the remote mode that stays off for Cue but stays in the code).

## Moving to a new Mac

Cue plans to buy a new Mac. An Apple Silicon Mac is the one upstream builds for first, so it needs no extra work; Intel support is the extra step in Pocket's plan. The guards and the Motive rules are in Pocket's code, so they move with it. What has to be done again, in this order:

1. Check the new Mac runs macOS 15 or later (iPhone Mirroring needs it).
2. Pair the iPhone in the iPhone Mirroring app. Mirroring links the phone to one Mac at a time, so Pocket runs on whichever Mac it's paired with. Unpair the old Mac if it stays in use.
3. Install Pocket from this repo's Apple Silicon build.
4. Grant Screen Recording and Accessibility again. macOS ties these to each Mac and never carries them over. `mirroir doctor` names the app that needs each one. On macOS 27 the Accessibility pane is renamed (see docs/install.md).
5. Copy the settings folder from the old Mac: `~/.pocket` (or `~/.mirroir-mcp` on a Mac set up before the rename). It holds permissions.json and settings.json (look-only and blocked apps, never-tap words). Don't copy `debug.log` (it can hold screen text), `paused.json`, or `serve-token` and `tls/` (remote mode stays off; make new ones if it's ever turned on).
6. Open Motive through Pocket and check the look-only and blocked app names still match the phone.
7. Run `mirroir doctor` and one screen read. Both should pass before Pocket touches the log.
8. Add a change log line here with the date and the new Mac.

## Change log

| Date | What changed | By |
| --- | --- | --- |
| 25 Dec 2026 | Motive commands planned (enter a line, a remark, the form, read a day; plan in Cue's project, approved "yes"). Decided: when a different line is already in the time slot, stop and ask. Step one on branch fresh-picture: a wait stops when the phone is picked up, and slow waits are measured in the debug log to find why the picture went stale. | Cue, with Claude |
| 24 Dec 2026 | Gates instead of blocks (Cue: "NO BLOCKS", then "ok" to the table in docs/POCKET-GATES.md), built on branch pocket-gates with the folder-column fix. Supersedes the blocked list and the never-allowed taps in B2 and B3: they now ask him on the Mac. Waiting on CI, an attack pass and his "ship". | Claude |
| 24 Dec 2026 | The gates shipped, then failed on Cue's Mac: no box seen, input let through. The box now uses `display dialog`, counts only a named button, refuses a yes under 0.7 s, and logs every answer (branch gate-box). | Claude |
| 24 Dec 2026 | The new box passed on Cue's Mac: allow, decline and no answer. Fixed the English search bar (launch_app opened nothing) and the Finance folder asking (branch search-bar). His finance app names stay in his own settings, not here. | Claude |
| 24 Dec 2026 | Motive read on Cue's phone: the app is "Motive Driver", and the certify button says "Sign Log", which was not guarded; nor was the dispatcher chat's send icon. Both ask now (branch motive-gates). Home also closes a search bar that stays open. | Claude |
| 24 Dec 2026 | First phone test of Home Screen input (build of d9742e2): opened a folder and turned three of its nine pages. Refused on page 4, wrongly: the text drawn inside one icon (x 267) sat 21 points from its own shifted label (x 246; iOS puts a cloud before the name of an offloaded app), one past the 20-point column band, so it counted as a fourth column. To fix with a test on this layout. Also seen: one tap on a folder icon was accepted but did not open it; a tap on its label did. A new build loses Screen Recording and Accessibility, since builds have no fixed signing identity; pocket-setup must keep its first config backup. | Claude |
| 24 Dec 2026 | Home Screen input shipped to main (Cue: "yes"). Not yet tried on his phone. | Cue, with Claude |
| 24 Dec 2026 | Home Screen recognition green in CI (run 51632897784): XCTest 4,828 of 4,828, swift-testing 371 of 371. Attack-pass fixes in (2 blockers, 2 majors, 2 minors). Waiting on Cue's "ship". | Claude |
| 24 Dec 2026 | Home Screen recognition built on branch pocket-home-screen (Cue: "yes"): swipes and taps on the Home Screen and its folders while look-only apps are set. Waiting on CI and Cue's "ship". | Claude |
| 24 Dec 2026 | Update-check fix shipped to main (Cue: "ship"): Pocket no longer tells him to install upstream's npm release. | Cue, with Claude |
| 24 Dec 2026 | Installed on Cue's Intel Mac (macOS 15.8.4) from the 23 Dec main build (checksum matched CI): ~/pocket/pocket, ~/.pocket/permissions.json (allow all; blocked Wallet, Cash App, Zelle, Mail, Messages; look-only Comdata, Sidekick, EFS; bank app names still to add), added to the Claude desktop app. Screen Recording and Accessibility granted to pocket; check_health all passed; first screen read worked. Doctor and check_health told him to update to upstream 0.57.0, so the update check was fixed on branch pocket-update-check (Cue: "ship"). | Cue, with Claude |
| 23 Dec 2026 | Rename shipped to main (Cue: "yes"). | Cue, with Claude |
| 23 Dec 2026 | Rename green in CI (run 51399009311): XCTest 4,807 of 4,807, swift-testing 371 of 371. Waiting on Cue's ship. | Claude |
| 23 Dec 2026 | Rename on branch pocket-rename (Cue: "yes"): `pocket` program, server name and `~/.pocket` (m6 done). | Claude |
| 23 Dec 2026 | Minor fixes shipped to main (Cue: "yes"). | Cue, with Claude |
| 23 Dec 2026 | Minor fixes green in CI (run 51378267019): XCTest 4,806 of 4,806, swift-testing 371 of 371. Attack-pass fixes in. Waiting on Cue's ship. | Claude |
| 23 Dec 2026 | Minor fixes m1 to m5 built on branch pocket-minors (Cue: "go"); m6 moved to the rename step. | Claude |
| 22 Dec 2026 | M1 to M4 shipped to main (Cue: "yes"). | Cue, with Claude |
| 22 Dec 2026 | M1 to M4 green in CI (run 51258394731, Intel runner): XCTest 4,802 of 4,802, swift-testing 371 of 371. Attack-pass fixes in. Waiting on Cue's ship. | Claude |
| 22 Dec 2026 | M1 to M4 built on branch pocket-majors (Cue: "yes"), with tests; how and their limits are under "How M1 to M4 were built". | Claude |
| 22 Dec 2026 | Blockers shipped to main (Cue: "yes"). | Cue, with Claude |
| 22 Dec 2026 | Blockers green in CI (run 51219574293, Intel runner): XCTest 4,789 of 4,789, swift-testing 371 of 371, none skipped. The attack pass's fixes are in. Waiting on Cue's ship. | Claude |
| 22 Dec 2026 | Blockers B1 to B4 built on branch pocket-blockers (Cue: "yes"), with tests for each; how they work and their limits are under "How the blockers were built". Nine upstream tests changed only where they assumed a tap or key sends with no screen read first. | Claude |
| 22 Dec 2026 | Step 1 and the Bible merged into main (Cue: "yes"). | Cue, with Claude |
| 22 Dec 2026 | Added "Moving to a new Mac" (Cue plans to buy one). | Cue, with Claude |
| 22 Dec 2026 | Step 1 done on branch pocket-ci-tests (f61756c, run 51187493200): every test runs and passes in CI, none skipped. XCTest executed 4,748 of 4,748 tests in 424 classes; swift-testing 375 of 375. SkillFileTests finds all 52 skills (pinned skills repo linked at .mirroir-mcp/skills); ACMEPebbleIssuanceTests runs against a real Pebble v2.10.3. The first try sat unrun for 15 minutes because GitHub had no free Mac runner; a rerun went through. Waiting on Cue's "ship" to merge into main; blockers B1 to B4 come next, on their own branch from here. | Claude |
| 22 Dec 2026 | Decisions recorded: Pocket's purpose is Cue's Motive log in full, so Motive is full access (certify and dispatcher messages wait for his yes); look-only apps Comdata, Sidekick, EFS; Co-Authored-By on commits; the three upstream test groups fixed at their cause (remove the release-workflow test, pin the skills repo, install Pebble). | Cue, with Claude |
| 20 Dec 2026 | Never-tap default list approved as written (Cue: "the list is fine"). | Cue |
| 20 Dec 2026 | Step 1 started on branch pocket-ci-tests (Cue: "do it all"): the workflow runs scripts/unit-tests.sh on every push, with the community skills repo cloned beside the checkout as the tests expect. First real baseline: all 375 swift-testing tests pass; XCTest has 3 classes failing on things Pocket doesn't have, not on its code: ReleaseWorkflowOrderTests (checks upstream's release workflow, which Pocket removed), ACMEPebbleIssuanceTests (needs the Pebble test certificate server) and SkillFileTests (expects an older layout of the skills repo). Upstream's rules forbid skipping tests, so whether to install Pebble, pin the skills repo or remove the upstream-only tests is Cue's call. | Claude |
| 20 Dec 2026 | B1 and M2 wording corrected after a fresh agent checked the table against the code (B1 opens every tool but doesn't lift the app and driving guards). | Claude |
| 20 Dec 2026 | Started this Bible with the security table from the 19 Dec review and the order of work. No code changed. | Claude |
