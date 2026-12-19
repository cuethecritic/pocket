# Pocket Bible

The master record for Pocket: what it is, how it's built and run, the rules and why, and every decision with its date. Update it in the same commit as any change to behavior, setup or rules. Read it before working on Pocket.

## What Pocket is

- Quincy (Cue) Freeman's own copy of mirroir-mcp (jfarcand/mirroir-mcp, Apache 2.0, by Async-IO), an MCP server that lets an AI drive a real iPhone through macOS iPhone Mirroring: read the screen, tap, swipe, type.
- Built for Cue now, with an easy path to let others use it later (Cue, 18 Dec 2026: "built for me now but with an easy path to scale if desired").
- Repo: github.com/cuethecritic/pocket, public. Public means anyone can read and copy it; only Cue (and collaborators he adds) can change it.

## How it's set up

- Imported unchanged from mirroir-mcp commit 7bf9ed0 (version 0.56.0, 18 Dec 2026). NOTICE credits the original; POCKET-CHANGES.md lists every change.
- Built on GitHub's Mac runners by `.github/workflows/pocket-build.yml`, after upstream's unit tests pass on Apple Silicon (`scripts/unit-tests.sh`, a run of 0 tests fails), on `main` and on feature branches: Intel (`macos-15-intel`, x86_64) and Apple Silicon (`macos-15`, arm64), kept as downloads for 30 days. No secrets, nothing published. Built without the optional embacle library, so Apple's own text recognition is used.
- Upstream's own automation (13 workflows, Dependabot, funding link) was removed on import: it publishes releases, needs the maintainer's secrets, and Dependabot opened 7 update requests and 42 runs on the first push.
- Cue's Mac is Intel. The upstream installer ships Apple Silicon only, which is why Pocket builds its own Intel binary.
- Runs only when the iPhone is locked and near a Mac that is on, with iPhone Mirroring connected. Cue's Mac is off while he drives, so Pocket works at a hotel or at home.

## Rules, and why

- **Security is top tier** (Cue, 18 Dec). Assume the AI can be wrong or tricked; put limits where the AI can't move them.
- **Read only on money and accounts.** Comdata, Sidekick and EFS are look-don't-touch. Wallet, Cash App, banks, Zelle, Mail and Messages are blocked. Same rule as Drive Hub.
- **Motive is read only.** It holds Cue's legal duty log; Pocket never types there or taps send, reply, accept, certify, sign or a duty status.
- **Approval on the Mac, not in chat.** Anything that sends, submits, accepts, posts or pays needs Cue's Mac password or Touch ID, so the AI can't approve its own action.
- **Never handle passwords or codes,** never sign in for Cue, never use Face ID or Touch ID.
- **No personal data in the repo.** Cue's settings (allowed, look-only and blocked apps, words), his skills and run state live only on his Mac or in his private skills.
- **Rename only what users see.** Internal names stay as upstream's so upstream fixes can still be merged. Pocket's own code goes in new `Pocket*` files with the smallest hooks into upstream files.
- **Keep the original credit.** LICENSE and the original copyright notices stay; changed files are marked; the name "mirroir" and its logo aren't used for Pocket.
- **Work like engineers.** Spec, plan, tasks, then code (GitHub Spec Kit), each approved by Cue. Every fix ships with a test that fails without it. Work on a branch; main only on Cue's word.
- **Pocket's own rules live in a `pocket` section of permissions.json** (`Sources/HelperLib/PocketRules.swift`, shape in `docs/pocket-permissions.example.json`). Built-in never-tap and confirm words always apply; the file can add words and read-only apps, never take the built-ins away, so no setting turns the rules off. Plain words match whole words in short, control-sized labels only (4 words or fewer), so a Motive message that mentions "send" isn't mistaken for a Send button; `/regex/` entries match any text.
- **Every run is logged** without secrets: tool names, outcomes, verified and approval flags only.

## Jobs

| Job | Status |
|---|---|
| Pinnacle load-board catch-up: read every Pinnacle dispatcher thread in Motive into Drive Hub | Spec, plan and tasks approved 18 Dec; building (`specs/001-pinnacle-catch-up/tasks.md`) |
| Motive duty-log catch-up | Later |
| Comdata history into Drive Hub (look only) | Later |
| Phone-only bio edits (Instagram, TikTok) | Later |
| Notifications forwarded to a home Mac | Later, to test |

## Before any commercial use

Not now. A trademark search on "Pocket" (Mozilla used the name for its read-later app until 2025), the terms of each app a customer would automate, and Apple's terms for iPhone Mirroring. The Apache 2.0 license allows selling and hosting as long as the notices stay.

## Decision log

| Date | Decision | Who |
|---|---|---|
| 18 Dec 2026 | Use mirroir-mcp's code to make our own; name it Pocket ("Pocket"). | Cue |
| 18 Dec 2026 | Security review before install: no hidden network calls, read-only by default, kill switches work, checksum-verified installer. Prebuilt binary is Apple Silicon only. | Claude, reviewed with Cue |
| 18 Dec 2026 | Repo public ("okay, its public...lets go"): public repos get free Mac builds; personal settings never go in it. | Cue |
| 18 Dec 2026 | Imported upstream unchanged; replaced its automation with one Pocket build for Intel and Apple Silicon; closed Dependabot's 7 requests and cancelled its runs. | Claude |
| 18 Dec 2026 | Use GitHub Spec Kit, for Pocket's own changes only ("should we use the github spec on it?"). | Cue |
| 18 Dec 2026 | First job is the Pinnacle catch-up (Cue: "ok"). Spec approved with: Drive Hub's reader fixes first (they shipped 15 Dec in Drive Hub 1.125.0), first run reads 7 days back, runs only when asked ("1. yes 2. ok 3. ok"). | Cue |
| 18 Dec 2026 | Room to scale: no Cue specifics in the engine; jobs are skills; data leaves through Claude, not Pocket. | Cue |
| 18 Dec 2026 | Security at the highest level: approval by Mac owner check, locked rules file, skip-all flag removed, message text is data, pinned and reviewed upstream merges, checksum on every build. | Cue |
| 18 Dec 2026 | Pocket keeps this Bible, updated with every change. | Cue |
| 18 Dec 2026 | Plan and tasks approved ("ok", "ok"); building starts with groundwork and the safety rules, before the catch-up itself. | Cue |
| 18 Dec 2026 | Drift kept down by one home per fact, a push check that the Bible changed with the code, and a script that checks its facts against the repo ("how do we minimize drift in the bible?"). | Cue |

## Change log

Every change to the code lives in [POCKET-CHANGES.md](../POCKET-CHANGES.md) (the license asks for it), newest first. It isn't repeated here, so the two can't disagree.

## Keeping this Bible true

- **One home per fact.** Rules, setup and decisions here; the list of code changes in POCKET-CHANGES.md; how a job works in its spec under `specs/`.
- **Checked on every push** by `.github/workflows/pocket-docs.yml`: a push that changes code, tests, build files or workflows without changing this Bible fails, unless a commit in the push says `Bible: unchanged because <reason>`.
- **Facts checked against the repo** by `scripts/pocket/check-bible.sh`: the upstream commit below must match NOTICE, and every workflow file must be named under Facts.
- **Read first, update in the same commit.** Pocket's instructions for AI assistants say so, and the Bible is re-read against the code before every ship.

## Facts (checked by scripts/pocket/check-bible.sh)

- Upstream commit: 7bf9ed085c5be1957d8f08e13843f3c3b357f5ac
- Workflows: pocket-build.yml, pocket-docs.yml
