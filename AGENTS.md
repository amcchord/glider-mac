# Agent Guide — Glider for Mac

A native Swift/macOS remake of Glider PRO (and Glider 4.0) built from John
Calhoun's GPL sources. This file explains how the project is organized, how
to build and test it, and the conventions that keep the port faithful.

## The one-sentence mental model

The original C source in `Reference/GliderPRO/Sources` is **the spec**; the
Swift engine in `GliderApp/Sources/Engine` is a line-by-line port of it, and
when behavior is in question you read the C (or the Glider 4 Pascal) and
match it.

## Build, test, run

```bash
cd GliderApp
xcodegen generate     # REQUIRED after adding/removing any source file
xcodebuild -project Glider.xcodeproj -scheme Glider build
xcodebuild -project Glider.xcodeproj -scheme Glider test
```

- The Xcode project is **generated** from `GliderApp/project.yml` by
  XcodeGen and is git-ignored. If a new file "can't be found in scope",
  you almost certainly forgot `xcodegen generate`.
- Tests live in `GliderApp/Tests` and run inside the app host, so
  `Bundle.main` resolves to the built app and all game assets are
  available. Render tests dump PNG frames to `/tmp/glider-*.png` — read
  those images to *visually* verify changes; it is the fastest feedback
  loop and catches things assertions miss.
- Release builds are ad-hoc signed. A ready-to-run copy is typically kept
  at the workspace root (`Glider.app`, git-ignored) and zipped to the
  user's Desktop when they ask for a test build.

## Repository layout

```
Reference/               # GPL originals (git-ignored, re-cloneable)
  GliderPRO/Sources/     # C source - THE SPEC for the engine
  GliderPRO/Houses/      # classic houses as BinHex
  Glider4/               # Pascal source, art, sounds, houses
  SourcesLF/             # CR->LF converted copies of the C for grepping
Tools/
  extract_assets.py      # one-shot asset pipeline (idempotent)
  glidertools/           # PICT decoder, snd->WAV, BinHex, Rez-text parser
  .venv/                 # python venv with rsrcfork + pillow
GliderApp/
  project.yml            # XcodeGen definition (the real project file)
  GameAssets/            # extracted assets, committed, bundled into the app
    Images/<id>.png      # PICT resources from Glider PRO.r by resource ID
    Sounds/<id>.wav      # snd resources; effect files are 1000 + Snd index
    Houses/*.glider-house/   # classic houses: house.dat + images/ + sounds/ + bounds.json
    Glider4/images|sounds    # raw Glider 4 era resources
    Glider4/pro/             # G4 art re-cut into PRO sheet layouts (see below)
    Glider4/houses/*.glider4 # original G4 house files (13,830 bytes each)
  Sources/Engine/        # platform-agnostic engine (NO AppKit imports)
  Sources/App/           # macOS shell
  Sources/Editor/        # house editor
  Tests/
```

## Engine architecture (Sources/Engine)

Each Swift file maps to original C files. When modifying behavior, diff
against the named C file in `Reference/SourcesLF/`:

| Swift file | Ported from | Contents |
| --- | --- | --- |
| `QDGeometry.swift` | — | `QDRect`/`QDPoint`/`PascalString` (Int16 fields, top-left origin, byte-exact) |
| `BinaryIO.swift` | — | big-endian reader/writer |
| `HouseModel.swift`, `HouseFile.swift` | `GliderStructs.h`, `HouseIO.c` | house binary format; must round-trip byte-exact |
| `GameConstants.swift` (`GC`, `Snd`) | `GliderDefines.h` | every constant, sound index, pict ID |
| `SrcRects.swift` | `StructuresInit*.c` | all sprite-sheet source rects |
| `HouseRuntime.swift` | `Room.c`, `House.c`, `Objects.c`, `ObjectRects.c` | room lookups, openings, lights, object rects |
| `GamePlay.swift` | `Play.c`, `Transit.c` | game state, frame loop, room transitions |
| `GamePlayGlider.swift` | `Player.c`, `Modes.c`, `Input.c` | glider physics and mode machine |
| `GamePlayInteractions.swift` | `Interactions.c` | hot-spot collisions, rewards, switches |
| `GamePlayObjects.swift` | `Objects.c`, `ObjectRects.c` | master object list, hot spot creation, object state |
| `GamePlayDynamics.swift` | `Dynamics*.c`, `RubberBands.c`, `Grease.c`, `Triggers.c`, `DynamicMaps.c` | dinahs, bands, grease, triggers, saved maps |
| `GamePlayRender.swift` | `RoomGraphics.c`, `ObjectDraw*.c`, `Render.c`, `Scoreboard.c` | room drawing, per-frame render, scoreboard |
| `PixelMap.swift` | — | QuickDraw-style software surface (CGContext, top-left origin, Mac 8-bit palette, dithered "gray pattern" fills) |
| `SpriteStore.swift` | — | PNG loading; composites color sheets with their 1-bit masks (mask ID = sheet ID + 1000, or `GC.maskIDs` for named picts) |
| `Glider4Importer.swift` | Glider 4 Pascal | G4 house parsing + conversion (see below) |

Key conventions:

- **Rendering model**: `backMap` is the fully drawn room; sprites are drawn
  into `workMap` each frame, the frame is composed into `finalMap`
  (scoreboard strip + room), then `back2WorkRects` restore the background
  behind sprites. No dirty-rect presentation — the whole frame is cheap.
- **Coordinates** are QuickDraw: Int16, top-left origin, y grows down.
  Rooms are 512×322 (`kTileHigh`); the scoreboard adds 20 px on top.
- **Fixed timestep**: 30 fps (`kTicksPerFrame = 2` at 60 Hz). All original
  frame-count constants assume this.
- **`Glider` is a class** (reference type) because the original aliases the
  glider through pointers during room transitions; converting it to a
  struct causes exclusivity crashes.
- The engine talks to the platform through closures on `GamePlay`
  (`playSound`, `onGameOver`, `onRoomTransition`, `onStereoToggled`, ...)
  — keep AppKit/AVFoundation out of `Sources/Engine`.

## House file format

`houseType` header + n × 348-byte `roomType`, each with 24 × 12-byte
`objectType` (a 9-variant union keyed by `what`, see `ObjectWhat`). All
big-endian, Pascal strings, garbage bytes preserved via `rawObjectSlots` /
`trailingBytes` so `testRoundTripAllBundledHouses` stays **byte-exact** —
never break that test; it is the compatibility guarantee with real
Glider PRO.

Rooms are located by (floor, suite); links between objects use a packed
"floor-suite combo" (`suite * 100 + floor + kNumUndergroundFloors`, version
≥ 0x0200 ordering) plus an object index — see
`HouseRuntime.extractFloorSuite` / `mergeFloorSuite`.

## Glider 4 support

Glider 4 houses (13,830-byte files, THINK Pascal record layout, spec in
`Reference/Glider4/.../G-Globals.p`) are converted to PRO houses at open
time by `Glider4Importer` + `Glider4Bundle`:

- Rooms become a single-floor strip (suite = room index).
- G4 backgrounds (PICTs 200-209) travel as custom backgrounds 3000-3009;
  wall openings ride in `room.bounds` (version-2.0 code | 32).
- **G4 `amount` fields are absolute screen coordinates**, not distances
  (vent/fan air columns, drip/toast/ball travel). Ducts (`extra`), exit
  rects and stairs (`amount`) carry 1-based destination room numbers,
  resolved to invisible PRO transports; out-of-range destinations mean
  "exit the house" → sentinel `who == 254` (`exitHouseWho`) wins the game.
- Every room gets an invisible light in slot 0 (G4 rooms are implicitly
  lit); G4 light switches wire to it.
- Clocks are yellow-clock objects carrying their own point value in the
  bonus `points` field; `isGlider4Era` on `GamePlay` suppresses the PRO
  clock hands/digits, and a per-house `objectRectOverrides` entry enlarges
  the yellow-clock slot to the G4 art's 32×28.
- Era art: `Tools/extract_assets.py:compose_glider4_pro_art()` re-cuts the
  G4 sprite sheet (PICT 128 + mask 129) into PRO sheet layouts, written to
  `GameAssets/Glider4/pro/` and copied into each converted bundle as
  per-house image overrides. Per-house images/sounds override the main
  assets **by resource ID** — that's the whole override mechanism.
- Era sound: `Glider4Bundle.soundMap` maps G4 snd IDs onto PRO effect
  slots. Music follows the G4 model: theme once per room entry
  (`MusicPlayer.playGlider4` / `glider4RoomChanged`), then the accelerating
  duh-dum bass pulse. The presence of `g4music.wav` in a bundle is the
  "this is a Glider 4 house" marker.

## App shell notes (Sources/App)

- `AppModel` (in `RootView.swift`) routes between picker / game / editor;
  raw `.glider4` files are converted transparently in `openHouse`.
- `GameSession` owns a `GamePlay`, drives it with a 30 fps Timer, publishes
  `CGImage` frames; `PixelScreenNSView` presents them with
  nearest-neighbor scaling and feeds keyboard events back.
- `AppSettings.shared` holds music/airflow/controls-sheet state (persisted
  via UserDefaults); `KeyBindings.current` stores the four gameplay key
  codes. The Options menu in `GliderCommands` binds to these.
- Music: `MusicPlayer.shared` sequences the PRO theme from sound segments
  2000-2006 exactly like `Music.c` (whole score on splash/game-over, sparse
  game score in play; room transitions call `kick()`/`prod()`).
- High scores are UserDefaults; saved games are JSON snapshots of the whole
  house + progress (`SavedGameStore`).

## Testing philosophy

- `HouseFileTests` — byte-exact round trip of all bundled houses (sacred).
- `GameplayTests` — physics sanity + a multi-house random-input fuzz.
- `Glider4ImportTests` — era assets present, vents lift, candles burn+lift,
  glider can traverse rooms.
- `RenderTests` — dump real frames to `/tmp` for eyeballing.

When fixing gameplay bugs: reproduce with a focused test that drives
`GamePlay.stepFrame()` directly (no UI needed), read the original C/Pascal
to determine correct behavior, fix, and keep the test.

## Workflow expectations

- The repo is `github.com/amcchord/glider-mac` (private); commit and push
  to `main` when the user asks for a checkpoint or a feature lands.
- When the user asks for a test build: build Release, copy `Glider.app` to
  the workspace root, and `ditto -c -k --keepParent` a zip to
  `~/Desktop/Glider.zip`.
- The user play-tests against childhood memory of the originals — treat
  their reports as ground truth, then confirm the mechanism in the original
  source before fixing.
- Style: no ternary operators; shell scripts should be idempotent.

## Known gaps / future work

- Two-player "him & her" mode, QuickTime movies on in-game TVs, idle demo
  playback, and room-transition wipes are not implemented.
- The iPad/iPhone port is anticipated: keep `Sources/Engine` free of
  AppKit; only `PixelScreenNSView`, sound/music players, and the SwiftUI
  shell should need platform work.
- Proper Developer ID signing/notarization if distribution goes beyond the
  user's own machines.
