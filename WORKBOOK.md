# Glider working record

Native Swift Glider PRO / Glider 4 for macOS, iPhone, and iPad. Engine behavior
is checked against the original C and Pascal under `Reference/`; build and
release commands are in `AGENTS.md` and `Tools/testflight.sh`.

## Current work — 2026-09-15

Usability, native iPad support, and Glider 4 fidelity pass, followed by TestFlight.
Integration checkout: project root, branch `main`, baseline `0b4a4b1`.
The pre-existing edit to `Tools/glidertools/__init__.py` is unrelated.

Implemented native iPad layouts, safer pause/menu input, searchable house
selection, save feedback, and Pascal-backed Glider 4 corrections. Version 1.2.

Corrected audit findings:

- Current phone control geometry covers the playfield on iPad.
- Glider 4 intake ducts inherit PRO's much larger suction rectangle.
- Invisible bonus / exit rectangles lose their original dimensions.
- Shredders are imported as on even when the house stores them off.
- Room enemies inherit PRO spawn positions and timing.
- G4 bands incorrectly stop at their first enemy; the original hits several.
- G4 permits 16 animated hazards separately from its 16 furniture slots.
- Airflow display toggles should not reset live enemies or airborne bands.
- Room boundaries, fan-facing preservation, and power-switch cooldown differ
  from PRO. Saved conversions must receive fixes without losing prizes.
- Game-over glyph cropping incorrectly flipped source coordinates; its
  letter/trail timing now follows the original 60 Hz delays.

Verification: 81/81 macOS-hosted tests passed, including byte-exact PRO house
round trips, linked G4 houses/Monty Hall, grease, lighting, and new fidelity
and touch-layout tests. Universal iOS simulator build passed. Visual evidence
is in `evidence/2026-09-15/` (iPhone 17 Pro; iPad mini, 11-inch, 13-inch).

Released code: `89ef59c`. Universal version **1.2 (202609160230)** uploaded
successfully to App Store Connect at 22:31 EDT; Apple accepted the package
for processing. Previous archive retained in `dist/Glider-iOS-pre-1.2.xcarchive`.

Next action: user playtesting through TestFlight after Apple processing,
especially landscape tablet thumb reach and physical controllers.
Release outcome and limitations are recorded in `docs/progress/JOURNAL.md`.
