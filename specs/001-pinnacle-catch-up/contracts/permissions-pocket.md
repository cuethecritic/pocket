# Contract: the `pocket` section of permissions.json

Added beside upstream's keys (`allow`, `deny`, `blockedApps`, `perApp`, `skipElements`), which keep working as before.

```json
{
  "allow": ["tap", "swipe", "scroll_to", "launch_app", "press_back", "press_home"],
  "blockedApps": ["Wallet", "Cash App", "Zelle", "Mail", "Messages", "<bank apps>"],
  "pocket": {
    "neverTap": ["Send", "Reply", "Accept", "Decline", "Certify", "Sign", "/^(ON|OFF|D|SB|PC|YM)$/", "Transfer", "Pay", "Withdraw", "PIN", "Lock"],
    "confirmTap": ["Submit", "Confirm", "Post", "Buy", "Order"],
    "readOnlyApps": ["Motive", "Comdata", "Sidekick", "EFS"],
    "strictTypedText": true
  }
}
```

Behavior:
- A tap whose screen text matches `neverTap` is refused with the matched word.
- A tap matching `confirmTap` returns "approval needed" with an id; Pocket shows the action on the Mac and asks for the owner check; the tap runs only after it passes, once, within 2 minutes, on the same screen.
- In a `readOnlyApps` app, `type_text` is refused and a tap must land on text Pocket can read that isn't on either list.
- A missing or broken `pocket` section means the safest settings, never none.
- Cue's real file lives only on his Mac. The example above is the shape, not his values.
