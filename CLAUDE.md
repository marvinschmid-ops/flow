# Flow — workout app (iPhone, SwiftUI)

- Plan + status: Claude artifact "Workout App — Project Dashboard"; design: "Flow — Design (Stage 1)" (Soft Dawn colors in `Flow/FlowApp.swift`).
- No Xcode on the Mac: `project.yml` (XcodeGen) → CI `.github/workflows/build.yml` builds an unsigned ipa on every push to main and publishes release `build-<n>` with `flow.ipa` + `apps.json`.
- Install: AltStore → Sources → add `https://github.com/marvinschmid-ops/flow/releases/latest/download/apps.json`. Reliable path when AltStore hangs: iPhone on USB, Option-click AltServer → Sideload .ipa.
- Bump `MARKETING_VERSION` in project.yml for real releases; build number = CI run number.
- Music: `Flow/Jellyfin.swift` (Quick Connect login, account in Keychain, server address typed in the Me tab; never commit it, the repo is public). Source per mode; the bundled ambient bed is the fallback.
- `Routine` = timed run (meditate/stretch steps with a mode). `Template` = saved gym routine. Combined session = `SessionPlan` (editable blocks) → `parts`: guided runs and lifts, run in turn by `SessionView`. Check: `swiftc Flow/Model.swift Flow/Jellyfin.swift Flow/Lift.swift checks/main.swift -o /tmp/c && /tmp/c [server] [export.csv]`.
- Gym: `Lift.swift` (pure: sets, CSV import, ranking, Pull day), `LiftLog.swift` (JSON files in Application Support + `Gym` rest timer/audio), `GymView.swift`. Training data never goes into this public repo; tests use made-up rows.
- Backup: `Backup.swift` POSTs all workouts to the study API `/api/flow` (source `~/homelab/apps/study/server.py`; merge by id, never deletes; Tailscale login, no password). If deleting workouts is ever added, it needs a tombstone there.
