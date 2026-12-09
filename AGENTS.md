# Agent Guide — Glider for Mac, iPhone & iPad

A native Swift remake of Glider PRO (and Glider 4.0) built from John
Calhoun's original sources, shipping on macOS, iPhone, iPhone Duo, and native iPad
with one shared engine. This file explains how the project is organized,
how to build and test it, and the conventions that keep the port faithful.

## The one-sentence mental model

The original C source in `Reference/GliderPRO/Sources` is **the spec**; the
Swift engine in `GliderApp/Sources/Engine` is a line-by-line port of it, and
when behavior is in question you read the C (or the Glider 4 Pascal) and
match it.

## Build, test, run

```bash
cd GliderApp
xcodegen generate     # REQUIRED after adding/removing any source file
xcodebuild -project Glider.xcodeproj -scheme Glider build        # macOS
xcodebuild -project Glider.xcodeproj -scheme Glider test         # all tests
xcodebuild -project Glider.xcodeproj -scheme Glider-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build # iPhone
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
- iPhone verification loop: build for the simulator, `simctl install` +
  `simctl launch`, then `simctl io ... screenshot` and read the PNG. The
  launch arguments `-autostartHouse <name>` (and optionally `-autoplay 1`)
  jump straight into a house so no touch input is needed.
- iPhone distribution: `Tools/testflight.sh` archives `Glider-iOS` with
  automatic distribution signing and uploads to App Store Connect /
  TestFlight (unique timestamp build number per run). It prefixes PATH
  with `/usr/bin` because a Homebrew `rsync` breaks Xcode's IPA packaging
  with a bare "Copy failed".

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
  notarize.sh            # macOS Developer ID signing + notarization
  testflight.sh          # iOS archive + App Store Connect upload
  .venv/                 # python venv with rsrcfork + pillow
GliderApp/
  project.yml            # XcodeGen definition (the real project file)
  Info.plist             # macOS target plist
  Info-iOS.plist         # iPhone/iPad orientations, imports and device support
  Resources/Assets-iOS.xcassets  # iOS app icon
  GameAssets/            # extracted assets, committed, bundled into the app
    Images/<id>.png      # PICT resources from Glider PRO.r by resource ID
    Sounds/<id>.wav      # snd resources; effect files are 1000 + Snd index
    Houses/*.glider-house/   # classic houses: house.dat + images/ + sounds/ + bounds.json
    Glider4/images|sounds    # raw Glider 4 era resources
    Glider4/pro/             # G4 art re-cut into PRO sheet layouts (see below)
    Glider4/houses/*.glider4 # original G4 house files (13,830 bytes each)
  Sources/Engine/        # platform-agnostic engine (NO AppKit imports)
  Sources/Shared/        # cross-platform shell layer (session, audio, assets)
  Sources/App/           # macOS shell (AppKit/menu bar specifics)
  Sources/iOS/           # iPhone shell (touch controls, panels, picker)
  Sources/Editor/        # house editor (macOS only)
  Tests/                 # run in the macOS app host
```

Targets (all defined in `project.yml`): `Glider` (macOS) compiles
App + Editor + Engine + Shared; `Glider-iOS` compiles iOS + Engine +
Shared; `GliderTests` hosts in the macOS app, so anything needing test
coverage must live in Engine or Shared (that is why the touch-zone logic
is in `Shared/TouchZones.swift`, not `Sources/iOS`).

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
- Glider 4 flight is **not** PRO flight, and the differences are in
  `isGlider4Era` branches rather than a second engine. The ones that
  define the feel: velocity is direct in both axes (no inertia - gravity
  is a flat 3 px/frame, vents clamp it to -6); the keyboard can never
  turn the glider around (only fans flip `isRight`, so both keys down
  means "left"); energize replaces the key thrust with a flat ±16 and
  costs a battery unit per frame; rubber bands fly dead flat at 16, one
  at a time, hitting only the room's animated hazards, with no gravity,
  no bounce and no recoil, and auto-repeating while fire is held; the
  game gives five gliders; a fresh glider re-forms at y=27 (`40 + vShift`) in the corner
  the room was entered from. Hazards run at G4 speeds (dart 8/1, copter
  drift 4, balloon 3) and the Mac Plus is lethal. `Glider4PlaytestTests`
  covers all of this - it is the guard against the PRO behaviours
  creeping back in.
- Era sound: `Glider4Bundle.soundMap` maps G4 snd IDs onto PRO effect
  slots. Music follows the G4 model: theme once per room entry
  (`MusicPlayer.playGlider4` / `glider4RoomChanged`), then the accelerating
  duh-dum bass pulse. The presence of `g4music.wav` in a bundle is the
  "this is a Glider 4 house" marker.

## Shared shell layer (Sources/Shared)

Everything both platforms need, Foundation/AVFoundation only:

- `GameSession` owns a `GamePlay`, drives it with a 30 fps Timer, publishes
  `CGImage` frames, and handles input, pause, saved games and high scores.
- `SoundPlayer` / `MusicPlayer` — AVAudioEngine playback. `MusicPlayer`
  sequences the PRO theme from sound segments 2000-2006 exactly like
  `Music.c` (whole score on splash/game-over, sparse game score in play;
  room transitions call `kick()`/`prod()`). Both restart their engines if
  not running (iOS interruptions) and call `AudioSessionSetup` first,
  which configures the `AVAudioSession` on iOS and no-ops on macOS.
- `AssetStore` / `HouseBundle` — bundled-house discovery and per-house
  image/sound override resolution by resource ID.
- `Glider4Bundle`, `SavedGameStore`, `AppSettings` (music/airflow state).
- `TouchZones.swift` — pure geometry/state for the iPhone tap zones
  (kept here so the macOS-hosted tests can cover it).

## macOS shell notes (Sources/App)

- `AppModel` (in `RootView.swift`) routes between picker / game / editor;
  raw `.glider4` files are converted transparently in `openHouse`.
- `PixelScreenNSView` presents frames with nearest-neighbor scaling and
  feeds keyboard events back.
- `KeyBindings.current` stores the four gameplay key codes (macOS virtual
  key codes); the Options menu in `GliderCommands` binds to
  `AppSettings.shared`, and `ControlsSheet` handles remapping.

## iPhone and iPad shell notes (Sources/iOS)

- iPhone and iPad support portrait, landscape and adaptive window sizes.
  On Duo build with Xcode 27.1 or later. Read the window's actual division
  and occlusion regions. Never infer a fold from a device name or aspect
  ratio. Both closed and fully open displays may have no division.
  With a horizontal fold (laptop mode), the complete room raster fills
  the unobstructed upper pane without cropping. Put the native scoreboard
  and Pause on the lower pane with the touch controls; attaching a keyboard
  hides only the pads. Keep other poses at the original room aspect ratio.
  Controls stay outside the room and remain usable while rotating or folding.
  `MobileAppModel` (in `MobileRootView.swift`)
  routes picker / game; there is no editor on iOS. The picker lists
  bundled and imported houses. `ImportedHouseLibrary` copies the selected
  house and linked resources from the security scope into Application Support
  and keeps same-named imports, saves and boards separate.
- Touch controls: the whole screen is one multi-touch layer
  (`TouchControls.swift`), driven by a `TouchLayout` (in
  `Shared/TouchZones.swift`) that `MobileGameView` derives from the real
  screen size. Each screen edge has three controls across the pillarbox:
  fire above, movement in the middle, and energize below. The left movement
  control holds back/left; the right holds forward/right. An explicit
  movement hold determines direction even when the other thumb presses the
  opposite-side energize control. With no movement held, an energize control
  supplies its own side's direction. A quick tap between the pads pauses.
  A `UITouch` binds to a *control* at touch-down and keeps it if the thumb
  drifts; touches that start in the middle never become controls.
  Backgrounding the app pauses and saves
  (`GameSession.handleAppBackgrounded`); the picker offers a Continue row
  for the last house with a save.
- `ControlPanelsView.swift` draws the pillarbox fill plus `ControlPadsView`,
  the legend. The legend is laid out from the *same* `TouchLayout` as the
  hit testing, so labels always mark the regions that trigger them - keep
  it that way. Glyphs are vertically centered, with subtle pad dividers;
  phone safe-area insets move glyphs away from the camera housing.
  iPad room art uses the largest whole physical-pixel multiple that fits
  (`TouchLayout.standard(displayScale:)`), with pixel-aligned origins. Touch
  gutters yield space to the room while keeping at least 44-point targets.
  `KeyboardPresence` observes GCKeyboard attachment: connected keyboards hide
  the pads and let the room use the entire canvas; disconnect restores them.
  Layout changes clear held input. Clean scaling may leave a small letterbox.
  The
  512×322 room is cropped from the engine frame; the native status bar has
  its own height (56 points, or stacked rows in narrow windows). Phones
  retain aspect-fit room scaling with a 44-point native bar. Scores and
  counters reserve their full width; only the room title may truncate.
  `PixelScreenUIView` presents the cropped room with nearest-neighbor scaling.
- `MobileKeyboardSettings` saves iOS USB HID mappings separately from Mac
  key codes. The pause/help keyboard editor captures hardware keys, swaps
  conflicts, and restores defaults. Escape/Tab and Return stay reserved.
  Default aliases remain until their action is remapped. The gameplay
  responder reclaims focus after a menu closes and play resumes.
- `-autostartHouse <name>` / `-autoplay 1` launch arguments exist for
  headless simulator testing. `-autopause 1` shows the pause card.
- Keyboard and GameController input share the touch direction/energize
  mixer. Gameplay buttons must not dismiss pause or restart after death;
  explicit Return/Menu actions and onscreen buttons handle those choices.
- The shared controller router targets the active game window on Mac or
  mobile. Detaching a background window must not clear the foreground
  window's controller. Editor play-tests never write saves or scores.
- App-owned mobile dialogs live in `MobileFlightMenus.swift`, using the
  shared paper-and-ink `FlightPanel.swift` components. Keep copy, spacing,
  large-text scrolling, safe areas, and 44-point controls consistent. The
  system file picker remains native. Secondary panels and name editing set
  `GameSession.hardwareControlsSuspended` to prevent input escaping behind them.
- `GliderMobileUITests` runs with the `Glider-iOS` scheme on a simulator.
  Tests rotate real iPad presentations, use larger text and the keyboard,
  and retain screenshot attachments for visual review. Debug `-automodal`
  and `-autoImportError` fixtures select specific dialogs.
- Converted G4 bundles include `glider4.json`, preserving Pascal object
  rectangles and room enemy metadata. `GamePlayGlider4.swift` applies these
  rules without forcing them into PRO's fixed object geometry. Keep this
  sidecar with the converted bundle; raw imports regenerate it.

## Testing philosophy

- `HouseFileTests` — byte-exact round trip of all bundled houses (sacred).
- `GameplayTests` — physics sanity + a multi-house random-input fuzz.
- `Glider4ImportTests` — era assets present, vents lift, candles burn+lift,
  glider can traverse rooms.
- `RenderTests` — dump real frames to `/tmp` for eyeballing.
- `TouchZoneTests` — iPhone tap-zone mapping and multi-touch state.

When fixing gameplay bugs: reproduce with a focused test that drives
`GamePlay.stepFrame()` directly (no UI needed), read the original C/Pascal
to determine correct behavior, fix, and keep the test.

## Workflow expectations

- The repo is `github.com/amcchord/glider-mac` (private); commit and push
  to `main` when the user asks for a checkpoint or a feature lands.
- When the user asks for a test build: build Release, copy `Glider.app` to
  the workspace root, and `ditto -c -k --keepParent` a zip to
  `~/Desktop/Glider.zip`. For an iPhone build, run `Tools/testflight.sh`
  and let TestFlight distribute it (team 7PTN7E8EDS, bundle ID
  `com.mcchord.glider`, app record already exists in App Store Connect).
- The user play-tests against childhood memory of the originals — treat
  their reports as ground truth, then confirm the mechanism in the original
  source before fixing.
- Style: no ternary operators; shell scripts should be idempotent.

## Known gaps / future work

- Two-player "him & her" mode, QuickTime movies on in-game TVs, idle demo
  playback, and room-transition wipes are not implemented.
- iOS has no house editor. Keep `Sources/Engine` and `Sources/Shared` free of
  AppKit/UIKit so both shells stay thin.
- App Store release beyond TestFlight needs screenshots/metadata — and a
  think about the GPLv2-vs-App Store question first.
