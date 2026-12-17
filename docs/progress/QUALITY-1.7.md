# Glider 1.7 quality checklist

Baseline: GitHub main `0e89514`, version 1.6. Scope: existing gameplay,
interfaces, saves, house editing, iPhone Duo support and GitHub distribution.
New game modes and App Store submission are not part of this pass.

## Round 1 — reproduce, fix, and test

- [ ] Duo: check all four poses; keep the entire upper laptop pane for the
  room and give compact book panes enough room for counters and thumb pads.
- [ ] Duo: correct inset calculations when the window ends near a fold.
  Ignore ambiguous multi-finger pause gestures.
- [ ] Menus: keep room search and credits clear of a fold. Make narrow,
  large-text and keyboard presentations usable; check title and dismissal.
- [ ] Map: preserve a requested whole-house fit on resize, keep the chosen
  room selected and make linked rooms easier to tap.
- [ ] Mac: add house search, exclude hidden selections from actions and
  distinguish a failed Resume from starting a new game.
- [x] Editor: protect imported originals and companion files on Save,
  retain versioned classic metadata, and test reopening the result.
- [x] Editor: track the saved revision through Undo and Redo. Keep earlier
  windows dirty if the user cancels a multi-window quit.
- [ ] Saves: check damaged save handling, checkpoint retirement and scores.
  Resolve linked Glider 4 imports consistently from any part or the folder.
- [ ] Gameplay: verify classic band launch and hit bounds, candle and steam
  lift, and PRO last-star scoring against the supplied Pascal and C.
- [ ] GitHub checks: choose a supported Duo runtime reliably and verify the
  companion keyboard checks actually run.

## Round 2 — integrated review and distribution

- [ ] Recheck initial fixes, boundary cases, and remaining regressions.
- [x] Restart cancelled House Explorer preview rendering and publish each
  batch once. Test immediate close/reopen without missing rooms.
- [ ] Keep Glider 4 object geometry and travel distances on copy and move.
- [ ] Run the Mac-hosted suite, including byte-exact house round trips, and
  exercise Duo, iPhone, and iPad builds. Inspect captures of the running app.
- [ ] Publish tested source checkpoints, release notes, and a signed,
  notarized universal Mac download. Check the downloaded asset and CI.
- [ ] Record evidence and any checks that still require physical hardware.
