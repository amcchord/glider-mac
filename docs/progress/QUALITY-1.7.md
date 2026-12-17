# Glider 1.7 quality checklist

Baseline: GitHub main `0e89514`, version 1.6. Scope: existing gameplay,
interfaces, saves, house editing, iPhone Duo support and GitHub distribution.
New game modes and App Store submission are not part of this pass.

## Round 1 — reproduce, fix, and test

- [x] Duo: check all four poses; keep the entire upper laptop pane for the
  room and give compact book panes enough room for counters and thumb pads.
- [x] Duo: correct inset calculations when the window ends near a fold.
  Ignore ambiguous multi-finger pause gestures.
- [x] Menus: keep room search and credits clear of a fold. Make narrow,
  large-text and keyboard presentations usable; check title and dismissal.
- [x] Map: preserve a requested whole-house fit on resize, keep the chosen
  room selected and make linked rooms easier to tap.
- [x] Mac: add house search, exclude hidden selections from actions and
  distinguish a failed Resume from starting a new game.
- [x] Editor: protect imported originals and companion files on Save,
  retain versioned classic metadata, and test reopening the result.
- [x] Editor: track the saved revision through Undo and Redo. Keep earlier
  windows dirty if the user cancels a multi-window quit.
- [x] Saves: check damaged save handling, checkpoint retirement and scores.
  Resolve linked Glider 4 imports consistently from any part or the folder.
- [x] Gameplay: verify classic band launch and hit bounds, candle and steam
  lift, and PRO last-star scoring against the supplied Pascal and C.
- [x] GitHub checks: choose a supported Duo runtime reliably and verify the
  companion keyboard checks actually run.

## Round 2 — integrated review and distribution

- [x] Recheck initial fixes, boundary cases, and remaining regressions.
- [x] Restart cancelled House Explorer preview rendering and publish each
  batch once. Test immediate close/reopen without missing rooms.
- [x] Keep Glider 4 object geometry and travel distances on copy and move.
- [x] Confirm Command-R before resetting an active run and keep suspended
  panels from passing menu commands into the game.
- [x] Recover matching Part 2 checkpoints and retired first-part scores.
  Reject corrupt or incomplete multi-file chains and handle the 328/329
  room boundary before converting packed room numbers.
- [x] Check Pascal `SetRoomState` on re-entry and restore. Restored air
  and spent trick bonuses persist for the flight. Keep the old room and
  title visible during all 16 frames of the time bonus.

## Round 3 — recheck combined changes on simulator postures

- [x] Use pickups on the collection frame. Check that Fire precedes
  Energize in Glider 4 and that the PRO frame order remains unchanged.
- [x] Reproduce the Duo landscape cover's hidden Haptics and Touch pads
  switches after a fold. Fit both columns, preserve the 44-point controls
  and drop optional symbols when they would split a button label.
- [x] Refuse to replace a damaged package or an unrelated file if a
  document is moved while open. Verify copied hazards after Save and reopen.
- [x] Compare the landscape cover picker against the phone and iPad.
  Give the list the same 16-point inset as search so section names and
  Continue don't touch the artwork on a window with a camera cutout.
- [x] Address the GitHub Actions runtime warning. Pin checkout and artifact
  actions, confirm uploaded results are readable and avoid rebuilding for
  documentation-only pushes. Workflow-only commit `674d35e`.
- [x] Run the Mac-hosted suite, including byte-exact house round trips, and
  exercise Duo, iPhone, and iPad builds. Inspect captures of the running app.
- [x] Publish tested source checkpoints, release notes, and a signed,
  notarized universal Mac download. Check the downloaded asset and CI.
- [x] Record evidence and any checks that still require physical hardware.

## Acceptance

Local final run at `6497e06` using Xcode 27.3 (27C47):

| Target | Passed | Scope |
| --- | ---: | --- |
| Mac | 239/239 | 19 suites including all bundled PRO round trips, classic routes, gameplay, imports, editor, audio, controls, renders and 180 folded-window configurations |
| iPhone 17 Pro, iOS 26.5 | 17/17 | UI including keyboard, map and large text |
| iPad 11, iPadOS 27.2 | 17/17 | UI including keyboard, rotation and map |
| iPhone Duo, iOS 27.1 | 13/13 | UI, portrait cover |
| iPhone Duo, iOS 27.2 | 13/13 | UI, landscape cover |

These are 299 passing test executions, not 299 distinct test cases.
The opt-in store screenshot task was not requested. Four synthetic key
tests ran on phone and tablet instead of Duo. Separately checked keyboard
remapping in Device Hub, all four postures, and a generic arm64 iOS Release
build with signing disabled. [Images and details](../../evidence/2026-12-16/README.md).

Physical hardware remains necessary to judge thumb reach, haptics and
comfort during a fold. No change to TestFlight or the App Store.

[Release CI](https://github.com/amcchord/glider-mac/actions/runs/49958215902)
passed 239 Mac, 13 Duo and 4 companion iPad keyboard tests.
[GitHub v1.7](https://github.com/amcchord/glider-mac/releases/tag/v1.7)
was published at the tested SHA. The expanded download passed signature,
staple, Gatekeeper and architecture checks.
