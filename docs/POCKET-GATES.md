# Pocket gates

Cue, 24 Dec 2026: "i dont want anything blocked. just gated... so gates NO BLOCKS". He approved the table below the same day ("ok").

A gate is a box on the Mac's screen. Pocket holds the input, shows what is about to happen, and sends it only if Cue clicks Allow. No answer in 45 seconds is a no.

| What Claude is doing | When it asks |
| --- | --- |
| Opening an app in `gatedApps` (Mail, Messages, finance apps) | Once per session (8 hours, or until the Claude app restarts) |
| Sending a message (a "Send" button, a control with no text where the app has its send button, Return in a chat, the same on a share sheet over any other app, or an unfamiliar Command shortcut) | Every time, with the top of the screen (who) and the message area (what) |
| A full sideways swipe over a row in a message app, which can archive or delete | Every time, or the same "Allow for now" as delete |
| A control holding a money, delete or sign-out word (built in, plus `skipElements`) | Every time |
| Delete, remove, erase or (in a message app) trash, when the app is known, and a control with no text in a mail app, which may be the bin | Every time, or "Allow for now": one hour, that app only. Never offered for "account", "all" or a control that also holds a money word, and it never covers a send |
| Motive's certify, sign, agree and send, its dispatcher chat's send button and Return, and other `askFirst` words | Every time |
| The first input in a look-only app (Comdata, Sidekick, EFS) | Once per session |

## How it holds

- **The answer never travels through the AI.** `OwnerGate` shows the box itself (`osascript`'s `display dialog`) and reads the name of the button clicked. No tool, argument or setting answers it, and a "yes" in chat does not either.
- **Don't allow is the default button,** so Return declines. A timeout, an error, an answer that names no button, or a yes in under 0.7 seconds is a no.
- **Every question is logged** in `~/.pocket/debug.log` with the answer and how long it took, and no screen text.
- **One question at a time, and no input while it is open,** so a second call cannot tap through the box.
- **What was approved is what runs.** After a yes to a tap or a send, the screen is read again. If the control, the recipient line or the text on the control's own row changed while the box was up, nothing is sent. For Return and shortcuts, only the recipient line is compared.
- **Screen text in the box is quoted and cut to length.** The first line is always Pocket's own.
- **Without a screen to ask on, every gate is a refusal:** `serve`, the tests, and any start that sets no asker.

## Still refused, not asked

Passwords, passcodes and sign-in codes (Cue types them), a screen that cannot be read, driving mode, taps that open an app with no name to show (the Dock, App Library, Notification Center: Claude uses `launch_app` instead), links that open an app (`sms:`, `mailto:`), the explorer in a gated or message app, a sideways `scroll_to` and a held finger that moves in a message app (Claude uses `swipe`, which asks), and anything Cue himself lists in `blockedApps`. When Pocket cannot tell which app is open, Claude opens the app with `launch_app` first, which returns to it where it was; then the questions can say what they are about.

## Attack pass (24 Dec 2026)

A separate agent found 15 problems in the first version, none shipped. Fixed: a delete's standing yes covering a send or a payment; "Send" buttons and Command shortcuts in mail raising no box; deep links and an unknown front app skipping the gates; a touch from the edge keeping a stale app name; the explorer tapping unasked; a long thread hiding the draft; acting on a screen read before the box; false "screen changed" answers. Left: two questions in one call can outlast a client's one-minute limit, so a late Allow may still act after the client gave up.

The same agent then checked the fixes and found more, also fixed before shipping: a drag that ends where it starts sent with no box; a message share sheet over Photos or Safari was not checked; repeated sideways scrolls, held-finger moves and drag steps could clear rows; a touch from the edge could not be lifted; an arrow read as one letter, Gmail's quick reply, reactions and a near-miss app name were missed; the explorer would run in a message app that is not gated. Mail's bin icon raised no box, which did not match the approved table: it now asks, with "Allow for now".

## First run on Cue's Mac (24 Dec 2026)

The shipped version let `launch_app` through twice with no box seen (nothing opened: Spotlight did not come up). It read a number from `CFUserNotificationDisplayAlert`; the same build waited and refused correctly on a CI Mac, so why his Mac answered is not known. The box now comes from `display dialog` and only a named button counts. A test shows the real box in CI. The gate was to be trusted only after all three answers worked on his Mac; they did the same evening (Allow, Don't Allow, and 45 seconds with no answer), and the log agreed each time.

The same run showed two smaller faults, fixed on branch search-bar: the phone's English search bar was not recognized, so no app opened by name; and the Finance folder asked, being one letter from Binance. Gated names now match one letter off, and names of three letters only exactly.

## Limits

- Where a send button sits is measured by thirds of the window, not known per app. The first use in Messages and Mail is watched.

- A money control that is only an icon, or says something like "Continue", holds no word and raises no box outside message apps. Claude's own rule covers it: no money moves without Cue's yes.
- Message apps are known by name (`PermissionPolicy.messageApps`). One Cue opens himself is not known to Pocket; with gated or look-only apps set, input there waits until `launch_app` names it.
- A program Cue lets control the whole Mac could click the box. Pocket's own input goes only to the phone's window, and not while a box is up.
