# Development journal

## 2026-09-15 — Native iPad and Glider 4 fidelity release

Repository/control checkout: `Glider`, `main`; baseline `0b4a4b1`.
User authorized implementation and TestFlight upload. The unrelated pre-existing
`Tools/glidertools/__init__.py` edit is preserved and excluded from this release.

Implemented:

- Universal iPhone/iPad app. Native portrait, landscape, and narrow-window
  tablet geometry keeps controls outside the original-aspect-ratio room.
- Searchable house picker, linked-house continuation deduplication, native
  scoreboard pause button, adaptive menus, and confirmed save feedback.
- Pausing clears input; gameplay presses no longer accidentally dismiss
  pause or discard game-over/continue/high-score choices.
- Original Pascal object rectangles retained in converted-bundle metadata:
  intake openings, invisible rewards/exits, fan airflow, guitar strings,
  shredder mouths and initial states, stairs, and last-duct arrival choice.
- Pascal enemy spawns, timers, speeds, full-sprite exit bounds, 16-enemy
  capacity, shot-fall velocity/score, and non-consuming multi-hit bands.
- Original room-edge thresholds, floor margin, fan-facing preservation,
  and power-switch cooldown. Airflow redraws preserve active game state.
- Save upgrade retains progress but adopts corrected conversion structure
  and initial state. Correct top-origin game-over glyph crops and timing.

Source references: `G-PlayUtils.p` (ExtractEventRects, ResetAnimate),
`G-PlayActive.p` (HandleBand, MoveAnimates, SearchRects, toggleIt),
`G-PlaySetUp.p` (GameOver), and existing PRO C regression coverage.

Validation:

- Scoped engine/import/control tests passed during development.
- Final consolidated `Glider` macOS test run: **81 passed, 0 failures,
  0 skipped**; `Test-Glider-2026.09.15_22-25-26--0400.xcresult` in Xcode
  DerivedData. Includes byte-exact house round trips, random gameplay fuzz,
  original-source fidelity, high-score/practice, and explorer tests.
- `Glider-iOS` simulator build passed on iOS 26.5 / Xcode 27.0.
- Inspected native iPhone 17 Pro and iPad mini/11-inch/13-inch screenshots,
  including gameplay, house picker, pause, and corrected game-over screen.
  Landscape and narrow-window touch geometry have automated coverage.
  Simulator windowing mode refused programmatic rotation, so landscape
  tablet screenshots remain unverified (portrait and phone landscape checked).
- `git diff --check` passed.

Limits: no physical-device thumb-reach or Bluetooth controller testing in
this pass. G4 animation art still uses the existing converted PRO sheet
layouts (including six balloon flight frames); this is not a claim of a
complete bit-for-bit audiovisual emulation. Thermostat persistence on room
reentry remains a future source-audit item.

Release outcome: implementation commit `89ef59c5b6860cc6ead72e3dc7b01e59e7808fc7`
pushed to `origin/main`. `Tools/testflight.sh` successfully archived and
uploaded **1.2 (202609160230)** on 2026-09-15 at 22:31 EDT. Apple reported
“Upload succeeded” and “Uploaded package is processing”; export exited 0.
Archive metadata confirms bundle `com.mcchord.glider`, version 1.2, arm64,
and device families 1 (iPhone) and 2 (iPad). TestFlight availability still
depends on Apple's processing/distribution workflow; not claimed ready yet.

The preceding archive is retained at `dist/Glider-iOS-pre-1.2.xcarchive`;
rollback is selecting the prior TestFlight build or rebuilding baseline code
with a fresh build number. No production backend or public App Store release
was changed. Next action: user TestFlight playtesting, particularly landscape
tablet handling and physical controller input.
