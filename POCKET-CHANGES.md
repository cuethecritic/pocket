# Changes from mirroir-mcp

Pocket started as an unmodified copy of mirroir-mcp (commit 7bf9ed0, version 0.56.0, 18 Dec 2026).
Every change made since is listed here, newest first.

| Date | Change |
|---|---|
| 18 Dec 2026 | Removed Tests/MCPServerTests/ReleaseWorkflowOrderTests.swift: it checks upstream's release.yml, which Pocket removed with the rest of upstream's automation. |
| 18 Dec 2026 | Added PocketRules (Sources/HelperLib/PocketRules.swift) and a `pocket` field on PermissionConfig (Sources/HelperLib/PermissionPolicy.swift, changed: one field and its init parameter). Tests in Tests/HelperLibTests/PocketRulesTests.swift. pocket-build.yml now runs upstream's unit tests first and runs on feature branches; pocket-docs.yml fails if any permissions.json is committed. |
| 18 Dec 2026 | Added docs/POCKET-BIBLE.md, the pocket-docs.yml check and scripts/pocket/check-bible.sh so the Bible can't drift from the code. |
| 18 Dec 2026 | Added Spec Kit (.specify/) and spec 001 Pinnacle catch-up with its plan. |
| 18 Dec 2026 | Removed mirroir-mcp's GitHub automation (all 13 workflows, Dependabot, funding link): they publish releases, need the maintainer's secrets, and Dependabot opened 7 update requests and 42 runs on the first push. Added one workflow, pocket-build.yml, that only builds the release binary on Intel (macos-15-intel) and Apple Silicon (macos-15) runners and keeps it as a download. Builds without the optional embacle library, so Apple's own OCR is used. |
| 18 Dec 2026 | Imported mirroir-mcp unchanged, added NOTICE and this file. Next: rename to Pocket, build for Intel Macs. |

## Rules for this repo
- This repo is public. Personal settings (permissions.json, blocked apps, account names) live only on Cue's Mac in ~/.pocket or ~/.mirroir-mcp, never here.
- Keep LICENSE and the original copyright notices. Mark changed files.
