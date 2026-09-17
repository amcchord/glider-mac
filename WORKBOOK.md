# Glider working record

Native Swift Glider PRO / Glider 4 for macOS, iPhone, and iPad. Engine behavior
is checked against the original C and Pascal under `Reference/`; build and
release commands are in `AGENTS.md` and `Tools/testflight.sh`.

## Current work — 2026-09-17

Replace generic mobile notices with a coherent paper-and-ink flight-log style,
clearer wording, safer choices, and adaptive spacing on iPhone and iPad.
Integration checkout: project root, branch `main`, baseline `4f68daa`.
The pre-existing edit to `Tools/glidertools/__init__.py` remains unrelated.

Implemented in version 1.3:

- Shared paper panels and buttons, readable headings, 44-point touch targets,
  persistent back controls, and scrollable content for large text/short windows.
- Rewritten welcome, pause, help, results, scores, import-error, end-run, and
  practice-continuation flows. Original Glider 4 death animation is retained.
- Save feedback and explicit consequences before ending a run or continuing
  outside high-score eligibility. Secondary panels and name entry own hardware
  input so Return/Menu cannot accidentally resume or restart behind them.
- Matching house-map header. The system file picker intentionally remains native.

Verification: full macOS-hosted suite passed **84/84**. All five mobile UI tests
passed on both iPhone 17 Pro and iPad Pro 13-inch (10 runs, no failures), covering
welcome/map, pause/help/save, end-run confirmation, scores/practice, import
errors, large text, rotation, and visible-keyboard name entry. Earlier iPad mini
checks also passed. Selected screenshots are in `evidence/2026-09-17/`.

Previous universal release: **1.2 (202609160230)**, implementation `89ef59c`.
Its native iPad and original-source fidelity work is recorded in
`docs/progress/JOURNAL.md`. No engine physics changed in the current pass.

Released code: `07ffc1e`. Universal **1.3 (202609171404)** uploaded successfully
to App Store Connect at 08:06 MDT; Apple accepted the package for processing.
The prior 1.2 archive is preserved at `dist/Glider-iOS-pre-1.3.xcarchive`.

Next action: user testing in TestFlight after Apple processing, especially
physical-device readability, thumb comfort, and VoiceOver. Release outcomes,
evidence, and limitations are in `docs/progress/JOURNAL.md`.
