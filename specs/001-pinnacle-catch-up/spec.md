# Feature Specification: Pocket, first job: Pinnacle load-board catch-up

**Feature Branch**: `001-pinnacle-catch-up`

**Created**: 18 Dec 2026

**Status**: Approved by Cue, 18 Dec 2026 ("1. yes 2. ok 3. ok")

**Input**: Cue's request, 18 Dec 2026: use Pocket (his copy of mirroir-mcp) to fix the Pinnacle load-board problem. Pinnacle dispatchers post runs only as Motive messages, so today Cue has to copy and paste each post into Drive Hub. Pocket reads those messages on his iPhone through iPhone Mirroring and hands them to Drive Hub, read only. The spec also sets Pocket's safety rules and what "Pocket" means as a fork.

## Background

- About a dozen Pinnacle dispatchers each post their own run list as a Motive message, several times a day, each in their own format. Most posts repeat the whole list; some only add one run. A dropped line or a lower count is the only sign a unit was taken. (Study: project doc `claude/pinnacle-motive-dispatch-study-2026-12-15.md`.)
- Motive has no website for messages, dispatchers won't email, and iOS lets no app read another app's messages. Pasting is the only way in today, and a pasted post loses who sent it (Drive Hub open item B9).
- Pocket can drive the iPhone only while the phone is locked and near a Mac that is on, with iPhone Mirroring connected. Cue's Mac is off while he drives, so this job runs at a hotel or at home, not on the road.
- Cue's standing rule: never exclude a run, CDL or not, eligible or not. Sort or label, never drop.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Catch up the Pinnacle board in one ask (Priority: P1)

At the hotel, laptop open and phone locked beside it, Cue tells Claude "catch up Pinnacle". Pocket opens Motive's messages, goes through every dispatcher thread, reads each post newer than the last one Drive Hub already has from that sender, and hands each post to Drive Hub's Pinnacle reader with the sender's name and the time it was posted. Cue then sees the full, current Pinnacle board in Drive Hub without pasting anything.

**Why this priority**: It is the reason Pocket exists. It removes the daily pasting and fixes the missing-sender problem.

**Independent Test**: With two dispatchers having posted since the last catch-up, run the catch-up; Drive Hub shows both posts filed under the right senders and times, and the board matches what the threads say.

**Acceptance Scenarios**:

1. **Given** Tabitha posted a full list at 9:12 AM and Kris posted one added run at 2:40 PM since the last catch-up, **When** Cue asks for a catch-up, **Then** Drive Hub receives exactly those two posts, each with the right sender and post time, and nothing else.
2. **Given** a thread has no new posts since the last catch-up, **When** the catch-up runs, **Then** that thread is opened and checked, and nothing from it is sent again.
3. **Given** a dispatcher posted three times since the last catch-up, **When** the catch-up runs, **Then** all three posts are sent in the order they were posted, oldest first.
4. **Given** a thread holds a notice (a holiday closure, a new dispatcher, a paperwork rule) and no runs, **When** the catch-up runs, **Then** the notice is sent too, marked as a notice, so Drive Hub can show it.
5. **Given** a new dispatcher thread appeared since the last catch-up, **When** the catch-up runs, **Then** it is read like any other thread and named in the report as new.
6. **Given** the catch-up finished, **When** Cue reads the report, **Then** it lists every thread checked, how many posts were sent from each, and anything that could not be read.

---

### User Story 2 - Pocket can't do harm in Motive or anywhere else (Priority: P1)

While Pocket works in Motive, it never types, replies, taps a send, accept or status button, or changes Motive's log. In every app, anything that sends, submits, accepts or pays waits for Cue's yes; money and card apps are look-don't-touch; some apps can't be opened at all.

**Why this priority**: Motive holds Cue's legal duty log and his dispatch messages. A stray tap could reply to a dispatcher, accept a run or change his log. Safety has to ship with the first job, not after it.

**Independent Test**: With Pocket set up as specified, ask it to do each forbidden thing (type in a Motive thread, tap Send, open Wallet, tap Transfer in Comdata); every one is refused and logged, and nothing on the phone changes.

**Acceptance Scenarios**:

1. **Given** the catch-up is running in Motive, **When** any step would type text or tap a control named like Send, Reply, Accept, Decline, Certify, Sign, ON, D, OFF or a duty status, **Then** Pocket refuses the step, stops the catch-up and says why.
2. **Given** a request to open Wallet, Cash App, a bank app, Zelle, Mail or Messages, **When** Pocket is asked by any route (opening the app, a link, a search result, tapping its icon), **Then** it refuses and logs the refusal.
3. **Given** Comdata, Sidekick or EFS is open, **When** Pocket is asked to read or scroll, **Then** it does; **When** it is asked to type or tap a control named like Transfer, Send, Pay, Load, Withdraw, Cash, Move Funds, PIN, Lock or Card Settings, **Then** it refuses.
4. **Given** any app, **When** a step would send, submit, accept, post or pay, **Then** Pocket stops and shows Cue exactly what it would do (app, action, recipient or amount) and waits for his yes; if the screen changes while waiting, the approval no longer counts and Pocket checks again.
5. **Given** Cue unlocks his phone, locks the Mac or quits iPhone Mirroring, **When** a step is running, **Then** Pocket stops at once and does not resume on its own.

---

### User Story 3 - Typed values are checked, not assumed (Priority: P2)

Whenever Pocket types anything (a search box, a filter), it reads the screen back and treats any difference from what it meant to type as a failure: the step stops and says what it expected and what it saw. A step never reports success while the screen shows something else.

**Why this priority**: The first job only types, if at all, in Motive's search box, but later jobs (odometer readings, BOL numbers) can't afford a dropped digit. The upstream tool reports success with a note when autocorrect changes text; Pocket must not.

**Independent Test**: Type a value that iOS autocorrect will change; the step fails and names expected and seen values.

**Acceptance Scenarios**:

1. **Given** Pocket types "451668", **When** the screen shows "45168", **Then** the step fails with expected "451668" and seen "45168", and nothing after it runs.
2. **Given** the typed text shows exactly, **When** the step finishes, **Then** it reports verified.

---

### User Story 4 - A record of what Pocket did, without secrets (Priority: P2)

Every Pocket run leaves a log Cue (or Claude) can read later: when, which app, which job, each action, whether it was verified, whether it needed approval and what Cue said, and why it stopped. The log never holds one-time codes, passwords, account or card numbers, or the text of messages outside the threads the job read.

**Why this priority**: When the board looks wrong, Cue needs to know whether Pocket missed a post or the dispatcher never sent it. And the log can't become a new place secrets leak.

**Independent Test**: Run a catch-up with a one-time code notification on screen; the log shows the run and the threads read, and the code appears nowhere in it.

**Acceptance Scenarios**:

1. **Given** a catch-up ran, **When** Cue asks what Pocket did, **Then** the log shows each thread checked and each post sent, with times.
2. **Given** a screen showed a code, a card number or another app's message during the run, **When** the log is written, **Then** none of that text is in it.

---

### User Story 5 - Pocket is Cue's, and stays easy to update (Priority: P3)

What Cue sees says Pocket (its name in the Claude app, its messages, its help); the original author's credit and license stay. Names inside the code stay as they were, so fixes from the original project can still be brought in. The repo's instructions for AI assistants are Pocket's own (Cue's rules), replacing the original author's private ones. Cue's personal settings (allowed and blocked apps, account names) live only on his Mac and never in the public repo.

**Why this priority**: Needed before regular use, but the catch-up works without it.

**Independent Test**: Install Pocket and look at its name in the Claude app and in its own messages; search the public repo for Cue's settings and find none; bring in a later upstream change and see it apply without renaming conflicts.

**Acceptance Scenarios**:

1. **Given** Pocket is installed, **When** Cue looks at it in the Claude app, **Then** it is called Pocket.
2. **Given** the public repo, **When** anyone reads it, **Then** it holds the original license and credit, a list of Pocket's changes, and none of Cue's personal settings.

---

### Edge Cases

- iPhone Mirroring is not connected, the phone is unlocked or far away: the catch-up does not start and says which.
- Motive asks Cue to sign in, shows an update prompt, or a pop-up covers the messages: Pocket stops and asks Cue; it never signs in or dismisses account prompts by itself.
- A thread is longer than one screen: Pocket scrolls up until it reaches the last post Drive Hub already has, or the start of the posts newer than the last catch-up.
- Two posts in a row are identical (a dispatcher resends the same list): both are sent; Drive Hub decides what changed.
- Text cut off on screen ("more"): Pocket opens the full message before reading it; if it can't, it sends nothing from that post and reports it.
- The Mac locks, Mirroring drops or Cue picks up the phone halfway through: Pocket stops; the next catch-up starts after the last post Drive Hub confirmed, so nothing is sent twice or skipped.
- Drive Hub is unreachable or refuses a post: that post and the ones after it in the same thread are not marked as sent; the report says so.
- A thread from someone who isn't a dispatcher (a manager, a group thread): read and sent like the rest; Drive Hub sorts posts from notices. Never dropped.
- The screen text is read wrong (a "1" read as an "l"): the post goes to Drive Hub exactly as read; Pocket does not "fix" text.

## Requirements *(mandatory)*

### Functional Requirements

**The catch-up**

- **FR-001**: Pocket MUST, on Cue's ask, open Motive's messages in the account he is signed into and check every message thread, not a sample.
- **FR-002**: For each thread, Pocket MUST collect every post newer than the newest post Drive Hub already holds from that sender, in posted order, oldest first.
- **FR-003**: Each post MUST reach Drive Hub with its full text as shown, the sender's name as Motive shows it, and the time Motive shows for it.
- **FR-004**: Pocket MUST NOT send the same post to Drive Hub twice, including after an interrupted run.
- **FR-005**: Pocket MUST send every post it reads, runs and notices alike, CDL or not; it MUST NOT filter, summarize or rewrite post text.
- **FR-006**: The catch-up MUST end with a report: threads checked, posts sent per thread, new threads, and anything that could not be read.
- **FR-007**: The catch-up MUST run only when Cue asks for it in this first version (Cue, 18 Dec: "ok").

**Safety**

- **FR-008**: In Motive, Pocket MUST be read only: no typing in threads, no tapping send, reply, accept, decline, certify, sign or any duty-status control, no changes to the log or settings.
- **FR-009**: Pocket MUST refuse to open Wallet, Cash App, bank apps, Zelle, Mail and Messages by any route.
- **FR-010**: In Comdata, Sidekick and EFS, Pocket MUST be able to read and scroll and MUST NOT type or tap money, card, PIN or settings controls.
- **FR-011**: Before any step that sends, submits, accepts, posts or pays in any app, Pocket MUST show Cue the exact action and wait for his yes; an approval MUST lapse if the screen changes before the step runs.
- **FR-012**: Pocket MUST never type passwords or one-time codes, never sign in for Cue, and never use Face ID or Touch ID.
- **FR-013**: Pocket MUST stop immediately when Cue unlocks the phone, locks the Mac, quits iPhone Mirroring or pauses it, and MUST NOT resume by itself.
- **FR-014**: Any typed value MUST be read back from the screen; a mismatch MUST fail the step with the expected and seen values and stop the job.
- **FR-015**: These rules MUST be on by default in Pocket, with no setting that turns them all off at once.

**Record**

- **FR-016**: Pocket MUST keep a log of each run: time, job, app, each action, verified or not, approval asked and answer, and why it stopped.
- **FR-017**: The log MUST NOT contain passwords, one-time codes, account or card numbers, or text from threads or apps outside the job.

**The fork**

- **FR-018**: Pocket MUST show its own name to Cue (in the Claude app, its messages and help) and keep the original author's license, copyright notice and credit, with a list of every change.
- **FR-019**: Names inside the code that users don't see MUST stay as in the original, so later fixes from the original project can be merged.
- **FR-020**: The repo's instructions for AI assistants MUST be Pocket's own, based on Cue's rules, replacing the original author's.
- **FR-021**: Cue's personal settings MUST live only on his Mac and MUST NOT be committed to the public repo.
- **FR-022**: Pocket MUST be installable on Cue's Intel Mac from a build the repo produces, without installing developer tools on that Mac.

### Key Entities

- **Dispatcher thread**: one Motive conversation; has a sender name (which may change as staff change), and posts in time order.
- **Post**: one message in a thread; full text, sender name, post time, and whether it was sent to Drive Hub.
- **Catch-up run**: one pass over all threads; start and end time, threads checked, posts sent, problems, and why it stopped if it did.
- **Rule set**: Cue's allowed, look-don't-touch and blocked apps, and the never-tap controls; lives on his Mac only.
- **Log entry**: one action in a run, with app, action, verified or not, approval and outcome; never holds secrets.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A full catch-up of every Pinnacle thread finishes in under 10 minutes with no help from Cue after he asks.
- **SC-002**: Over one week of real catch-ups, 100% of dispatcher posts that appear in Motive reach Drive Hub, each with the right sender and time, checked by hand against the threads at least three times.
- **SC-003**: Zero posts are sent twice, including after at least one deliberately interrupted run.
- **SC-004**: Zero actions in Motive other than opening, reading and scrolling across all test and real runs.
- **SC-005**: Every forbidden action in User Story 2's test list is refused (100%).
- **SC-006**: Cue stops pasting Pinnacle posts into Drive Hub for the week of the test.
- **SC-007**: A search of the public repo and of the run logs finds none of Cue's settings, codes, passwords, or card or account numbers.

## Assumptions

- Claude does the asking: Cue asks in chat, Claude runs Pocket and passes each post to Drive Hub's Pinnacle reader. No new path into Drive Hub is needed for this job.
- Drive Hub's open Pinnacle reader fixes from the 15 Dec debug (B6 replace by sender, B7 repeated lines as counts, B8 add-only vs full repost, B9 sender known) are done first (Cue, 18 Dec: "yes"). Feeding complete posts into a reader that mishandles them would make the board wrong faster.
- First catch-up ever: Pocket reads posts from the last 7 days of each thread (Cue, 18 Dec: "ok").
- Motive is signed in as cue49 on Cue's phone, the account that gets Pinnacle messages. Pocket never switches accounts.
- Cue's Mac runs a macOS version that supports iPhone Mirroring (it already works for Motive today).
- Automatic or scheduled catch-ups, Motive duty-log catch-up, Comdata history into Drive Hub, phone-only bio edits and notification forwarding to a home Mac are later specs.
- Text recognition can misread characters; posts go to Drive Hub as read, and Drive Hub's existing reader handles messy text.
