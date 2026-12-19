# Data model: Pocket, Pinnacle catch-up

All of it lives on Cue's Mac under `~/.mirroir-mcp/`, owner-only. None of it goes in the repo.

## Pocket rules (in permissions.json, `pocket` section)
- `neverTap`: words or /regex/ a tap may never land on (any app).
- `confirmTap`: words that need the owner's approval on the Mac before the tap.
- `readOnlyApps`: apps where typing is refused and taps must land on known, allowed text.
- `strictTypedText`: true by default.
- Fingerprint of the whole file, kept by Pocket; a changed file is refused until approved on the Mac.

## Approval
- id, the action (app, tool, the text under the tap), screen fingerprint, created, expires (2 min), used (once).
- States: asked → approved (owner check passed) → used; or → expired / refused / screen changed.

## Activity log entry (upstream, extended)
- time, tool, outcome, duration, app (name), verified (yes/no/not applicable), approval (asked/approved/refused/none). Never values or screen text.

## Catch-up state
- per thread (sender name as shown): newest post time sent to Drive Hub, last run time.
- per run: start, end, threads checked, posts sent per thread, new threads, problems, why it stopped.

## Post (sent to Drive Hub, not stored by Pocket)
- text exactly as read, sender, posted_at (Eastern, as Drive Hub expects).
