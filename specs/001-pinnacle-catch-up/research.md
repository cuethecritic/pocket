# Research: Pocket, Pinnacle catch-up

Checked 18 Dec 2026 against Pocket at commit 739ecce (mirroir-mcp 0.56.0) and Drive Hub main.

## R1. Are Drive Hub's Pinnacle reader fixes done?
- **Decision**: B6, B7, B8 are done (Drive Hub 1.125.0, 15 Dec: a post replaces its sender's runs on every list, the same line twice is two units, a short post that repeats nothing only adds). `read_pinnacle_post` already takes `sender` and `posted_at`, and 1.139.5 ignores a post older than the sender's newer whole list. B9 (sender unknown) is solved by Pocket reading the sender off the thread. Still needed: each sender's newest post time, so the catch-up knows where to stop reading.
- **Rationale**: without it, the catch-up reads back 7 days every time; Drive Hub would ignore old posts, but it wastes minutes and calls.
- **Alternatives**: keep the last-sent post per thread only on the Mac (works, but drifts if Cue also pastes by hand). Chosen: ask Drive Hub, keep a local copy as backup.

## R2. Do upstream's per-app rules and skip words protect a direct tap?
- **Finding**: no. `perApp` and `skipElements` apply during app exploration only (`PermissionPolicy.checkTool(_:forApp:)`, `GenerateSkillHandlers`). A plain `tap` with x,y checks only whether the tool is allowed at all. The confirm-word list (`DestructiveStepDetector`) guards skill runs from the CLI, not taps an AI makes.
- **Decision**: add `PocketTapGuard`: before tap, double_tap, long_press and drag, read the text at that point from the current screen and check it against never-tap words (refuse) and confirm words (ask for approval). Reuse upstream's confirm list and add accept, decline, submit, confirm, sign, certify.
- **Alternatives**: tap-by-text only (upstream tap takes coordinates; changing the tool shape breaks merges).

## R3. How does Pocket know which app is open?
- **Finding**: there's no general tracker; exploration sessions know their app; `launch_app` knows what it opened.
- **Decision**: `PocketAppTracker` records the app from launch_app, spotlight and app switcher, and clears it on press_home. Unknown app counts as read-only for typing (fail closed).

## R4. What happens when typed text differs on screen?
- **Finding**: `type_text` reads the text back; when autocorrect changed it the call still succeeds with a note (InputTools.swift, type_text description).
- **Decision**: a Pocket setting `strictTypedText` (on by default) turns that case into an error naming expected and seen text.

## R5. Is there already a log?
- **Finding**: yes. `ActivityLog` writes one JSON line per tool call to `~/.mirroir-mcp/activity/<day>.jsonl`, names and outcome only, never argument values or screen text, file mode 0600.
- **Decision**: keep it; add `verified` and `approval` fields (values never logged).

## R6. How can Cue approve so the AI can't approve for him?
- **Decision**: macOS's own owner check (LocalAuthentication: Mac password or Touch ID) shown on the Mac with the exact action. The AI never types passwords (Cue's rule), so a relayed "yes" isn't enough. Cue is beside the Mac whenever Pocket runs, because Mirroring needs the phone near it.
- **Alternatives**: a code shown in chat (the AI can read it); a phone prompt (the phone is locked and mirrored).

## R7. Installing on an Intel Mac without developer tools
- **Finding**: the build passes on GitHub's `macos-15-intel` runner (x86_64), artifact `pocket-darwin-x86_64`. A file downloaded through a browser is quarantined by Gatekeeper; macOS privacy grants (Accessibility, Screen Recording) attach to the exact signed file.
- **Decision**: download with the checksum, remove quarantine, sign it on the Mac (ad-hoc), grant the two permissions once, add to the Claude app as "pocket". Steps in quickstart.md.

## R8. Motive's message screens
- **Source**: project doc `claude/motive-app-inventory-2026-12-01.md` and the 15 Dec dispatch study (read through iPhone Mirroring). Threads list by name; messages show time; long posts may need "more".
- **Decision**: the catch-up skill names the screens it expects and stops when it sees anything else.

## R9. Room to scale
- **Decision**: Cue-specific things are settings and private skills; the engine stays generic; upstream's OAuth network mode stays off but intact. Before any commercial use: trademark search on "Pocket", app terms, Apple's terms.

## R10. Gemini deep research (18 Dec 2026), checked against the code

Cue had Gemini review mirroir-mcp. Each claim checked against upstream 7bf9ed0 where the code can answer it. Gemini's issue numbers, star counts, competitor tools and Swift SDK dates were not checked: this session has no access to upstream's GitHub issues.

- **Already handled upstream (Gemini is out of date):** Host header check on the network listener (421 on mismatch, PublicListenerRouter.swift); activity log keeps argument names, never values, so typed text is never stored; macOS input on versions not measured goes through HID by default (WindowInputPolicy.swift, citing #84 on macOS 27.3). Malformed permissions.json falls back to read-only, which is safe, only silent.
- **Doesn't apply to Cue:** the macOS 27.3 breakage (Intel Macs stop at macOS 26); the missing Intel npm download (Pocket builds its own x86_64 file); the unpinned get-mirroir.sh installer (Pocket doesn't use it); EU and Windows limits.
- **Taken into this plan:** passcode, password and one-time-code screens block typing; a foreground check after every tap so a Dock or App Switcher tap can't reach a blocked app; a stuck-loop stop; loud warning on a broken rules file; server-side approval (already planned as PocketApproval, so Gemini's top security point confirms the design).
- **Later, not this feature:** advertise fewer tools to save tokens; screen changes returned with each action; Do Not Disturb during unattended runs so a banner can't steal a tap (worth it before unattended runs); masking codes and card numbers in screen text sent to the AI; an in-chat live viewer.
- **Skipped:** moving to the official MCP Swift SDK (a big rewrite that would make upstream merges hard); Apple's on-device Foundation Models (needs Apple Silicon); the iOS 27 CoreDevice backend, multi-phone pools, Relay, mirroir-run parallel lanes and the skills catalog (none serve Pocket's job).
- **To check at install:** iPhone Mirroring on an Intel Mac needs the T2 chip, and Pocket needs macOS 15 or later. Confirm Cue's laptop has both before the install step.
