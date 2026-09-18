# Glider working record

Native Swift Glider PRO / Glider 4 for macOS, iPhone, and iPad. Engine behavior
is checked against the original C and Pascal under `Reference/`; build and
release commands are in `AGENTS.md` and `Tools/testflight.sh`.

## Current work — 2026-09-18

Version 1.4 improves iPad presentation and hardware keyboard support:

- The 512×322 room uses the largest whole physical-display-pixel multiple
  that fits. Touch gutters yield space to the artwork while keeping controls
  outside it with at least 44-point targets. The 11-inch iPad is now 4×;
  the current 13-inch iPad can use 5× (2.5 UIKit points per original pixel).
- Connecting a hardware keyboard hides touch pads and removes their reserved
  space. Disconnecting restores them and clears held input. Any space smaller
  than the next whole scale step stays letterboxed.
- A separate native status bar has complete numeric counters and score,
  clear labels, a 44-point pause button, and stacked layouts in narrow windows.
- Pause/help expose a keyboard editor with persistent mappings, collision
  swapping, and reset. iOS HID codes remain separate from Mac key bindings.

Verification: **91/91 macOS-hosted tests passed**. UI acceptance covers 8 tests
on iPad Pro 11-inch, 8 on iPhone 18 Pro (the large-text navigation helper was
corrected and that test rerun), and 2 layout/keyboard-mode tests each on iPad
mini and iPad Pro 13-inch. Runtime: iOS 27. Screenshots were inspected, and
raw room pixels were checked for uniform integer-size blocks. Evidence and
limitations: `evidence/2026-09-18/README.md` and `docs/progress/JOURNAL.md`.

Release Mac app built and signed successfully; `Glider.app` at the project
root and `~/Desktop/Glider.zip` contain the new build. Universal iOS 1.4 is
ready for the authorized TestFlight upload using AustinLand's existing vault.

Work started on `codex/ipad-pixels-keyboard` from `91b0d31`. The pre-existing
`Tools/glidertools/__init__.py` edit and concurrent App Store preparation
files are separate work and have been preserved. The latter adds a privacy
manifest to the generated build; it is not part of the iPad feature commit.

Previous release: **1.3 (202609171404)**, implementation `07ffc1e`.
Next action: complete upload, verify Apple's processing state, and record
its build number and TestFlight availability below and in the journal.
