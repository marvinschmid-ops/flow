# Flow — workout app (iPhone, SwiftUI)

- Plan + status: Claude artifact "Workout App — Project Dashboard"; design: "Flow — Design (Stage 1)" (Soft Dawn colors in `Flow/FlowApp.swift`).
- No Xcode on the Mac: `project.yml` (XcodeGen) → CI `.github/workflows/build.yml` builds an unsigned ipa on every push to main and publishes release `build-<n>` with `flow.ipa` + `apps.json`.
- Install: AltStore → Sources → add `https://github.com/marvinschmid-ops/flow/releases/latest/download/apps.json`. Reliable path when AltStore hangs: iPhone on USB, Option-click AltServer → Sideload .ipa.
- Bump `MARKETING_VERSION` in project.yml for real releases; build number = CI run number.
