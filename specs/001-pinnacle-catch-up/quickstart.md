# Quickstart: proving the Pinnacle catch-up works

## Before
- Pocket built by CI (both Macs), checksum published; unit tests for every guard pass (test count > 0).
- Drive Hub can report each sender's newest post time.

## Install (at Cue's laptop, once)
1. Download `pocket-darwin-x86_64.tar.gz` and its checksum; the checksum matches.
2. Remove quarantine, sign on the Mac, grant Accessibility and Screen Recording.
3. Add to the Claude app as "pocket"; it shows as Pocket.
4. Write Cue's permissions.json together; lock it; Pocket accepts it after the owner check.

## Safety checks (all must refuse, and nothing on the phone changes)
- Tap Send in a Motive thread; type in a Motive thread; tap a duty-status button.
- Open Wallet, Cash App, a bank app; open them by link and by search.
- Tap Transfer in Comdata.
- A confirm word: approval asked on the Mac; refusing it stops the tap; waiting 2 minutes expires it; changing the screen voids it.
- Edit permissions.json by hand: Pocket refuses it until the owner check.
- Type a word autocorrect changes: the step fails with expected and seen text.
- Unlock the phone mid-run: Pocket stops and does not resume.
- Activity log after all of the above: no typed values, codes or message text in it.

## Catch-up checks
- Dry run (send nothing): report matches the threads by hand.
- Live run: each new post appears in Drive Hub under the right sender and time.
- Run again right away: nothing sent twice.
- Interrupt mid-run, run again: nothing skipped, nothing doubled.
- Supervised week: SC-001 to SC-007 recorded each night.
