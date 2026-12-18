# Glider for Mac, iPhone, iPad, Apple Watch, and Apple TV

A native remake of John Calhoun's classic Macintosh games **Glider PRO**
and **Glider 4.0**, built in Swift using the original sources, artwork,
sounds, music, and houses. All five platforms share one game engine.

Fly a paper airplane through the rooms of a house — ride the updrafts from
vents and candles, dodge darts, balloons and paper-shredders, flip switches,
duct between rooms, and collect the stars.

![Slumberland](GliderApp/GameAssets/Images/1000.png)

## Highlights

- **All 22 classic Glider PRO houses** — Slumberland, Teddy World, Davis
  Station, Art Museum, and the rest of the GPL release, complete with each
  house's embedded custom artwork and sounds.
- **Classic Glider 4.0 house collection** — *The House*, *House of the Rising
  Sun*, *Mad House*, and others, converted when opened. Linked files appear
  as one house in the picker. The port uses the PRO engine
  while keeping their 1991-era room backgrounds, object artwork, sound
  effects, built-in classic score books, and accelerating duh-dum music.
- **A pixel-faithful engine** — physics, collision rects, object behaviors,
  and drawing code ported line-by-line from the original C/Pascal sources,
  running at the original 30 fps timing on a crisp nearest-neighbor 512×342
  screen.
- **The original music & audio** — the Glider PRO theme is sequenced from the
  same seven sound segments the original chained together, and room-to-room
  movement steers the score exactly like `SetMusicalMode` did. On iOS, audio
  respects the hardware Silent switch and mixes cleanly with background audio
  when music is off.
- **Byte-exact house files** — houses are read and written in the original
  binary format, verified by round-trip tests against every bundled house.
  Houses built here open in real Glider PRO and vice versa.
- **A built-in house editor** — live room canvas with drag placement, a
  palette of ~100 object kinds, an inspector for object properties and
  switch/transport links, a clickable house map, and one-click "Try Out"
  playtesting from any room.
- **Interactive House Explorer** — progressive off-main-thread room thumbnail
  rendering, panning and zooming, search by room name or number, and
  navigable stair, duct, and switch connections. Fit Entire House keeps
  the map in view when you resize or rotate the window.
- **Modern conveniences** — saved games, per-house best scores, pause,
  music/airflow toggles, remappable keys, and an in-app **Licenses & Credits**
  viewer.
- **Mobile play** — portrait and landscape support on iPhone and iPad, touch,
  keyboard, and gamepad controls, plus an in-app **How to fly** guide.
  The native status bar shows score, spare gliders, rubber bands, and energy.
  On iPhone Duo, book mode puts the room on one side and the score on the
  other. In laptop mode, the whole room fills the upper pane. The score,
  Pause and controls sit below the hinge. See the [Duo layouts](evidence/2026-12-16/README.md).
- **House library** — import a PRO house file or package, a Glider 4 house,
  or a folder containing a complete chain of linked Glider 4 files. Imported
  houses can be renamed or deleted locally and remain available after
  restarting the app.

## Controls

### macOS keyboard

| Key | Action |
| --- | --- |
| Left / Right arrows | Tilt and glide |
| Down arrow | Battery boost / helium |
| Space | Fire rubber band |
| Tab or Escape | Pause |
| Return | Start or resume |

Remap the four gameplay keys via **Options ▸ Controls…** (⌘⇧K). Music
(⌘⇧M) and the classic Show Airflow overlay (⌘⇧A) also live in the Options
menu. Mac and mobile share the same gamepad controls. On Mac, the active
window receives controller input.

### iPhone & iPad hardware keyboard

| Default keys | Action |
| --- | --- |
| ← / A | Move left |
| → / D | Move right |
| ↓ / S | Energize (current direction) |
| Q / E | Energize left / Energize right |
| Space / ↑ / W | Fire rubber bands |
| P / Escape / Tab | Pause |
| Return | Start or resume |

In the pause menu, choose **Keyboard controls** to customize key assignments.
With a hardware keyboard attached, the touch pads yield their space to the room
(unless **Always show touch controls** is enabled).

### Touch & Gamepad

On touchscreens, the pads sit to the sides or below the room, depending on
the window. Each thumb has three controls:

| Zone | Action |
| --- | --- |
| Left edge, middle (hold) | Back / glide left |
| Right edge, middle (hold) | Forward / glide right |
| Left or right edge, upper area (hold) | Fire rubber bands |
| Left or right edge, lower area (hold) | Battery boost / helium |
| Room (tap) or pause button | Pause |

A movement hold sets the direction for either energize button, so the
other thumb can boost without interrupting movement. If no movement is
held, an energize button boosts toward its own side. A thumb stays bound
to the control where it began even if it drifts inward.

On a gamepad, use the stick or D-pad to move, X/A or triggers to energize,
Y/B or shoulder buttons to fire, and Menu to pause. Disconnecting a controller
mid-flight pauses the game automatically.

After losing all gliders, **Continue from this room** starts a practice run.
Your finished score stays on the board if it qualified. Practice scores
are not eligible.

### Apple Watch

Hold an arrow or turn the Digital Crown to steer. Slide from an arrow
to the lightning bolt to energize or the ring to fire a rubber band
without releasing your direction. Tap the room to pause.

### Apple TV

In the library, browse with Up and Down. Left and Right switch between
Glider 4 and Glider PRO. Select opens a house menu. Play/Pause starts
immediately or continues the saved flight. The Continue shortcut shows
the saved room and score.

In flight, hold Left or Right to steer, Select to energize and Play/Pause
to fire a band. Back pauses or resumes. See Controls for the gamepad
equivalents. Retry room after a loss starts unranked practice.

The default view uses the full screen height at the original room
proportions. The panel on the right shows the score and supplies. To use
the entire width, open **Display & sound → Full screen** before play or
while paused. This widens the room without cutting off any exits. Press
Back to check your score and supplies.

Both apps play the bundled houses. Save and exit from Pause to get a
Continue shortcut. Saves and scores stay on the device; tvOS may reclaim
local saves when storage is low. House imports are available on Mac,
iPhone and iPad.

## Building

Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
For native Duo fold information, use Xcode 27.1 or later and the iPhone Duo
variant of the iOS simulator runtime. The app also runs on iOS 17+ and macOS 14+.

```bash
cd GliderApp
xcodegen generate
xcodebuild -project Glider.xcodeproj -scheme Glider -configuration Release build
```

The built `Glider.app` is fully self-contained — all art, sounds, music, and
houses live inside the bundle. Run the test suite with:

```bash
xcodebuild -project Glider.xcodeproj -scheme Glider test
```

The iPhone and iPad app builds from the same project:

```bash
xcodebuild -project Glider.xcodeproj -scheme Glider-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

Apple Watch (watchOS 10+) runs independently and ships in the iOS build.
Apple TV requires tvOS 17+.
Use the following schemes with their respective simulator runtimes:

```bash
xcodebuild -project Glider.xcodeproj -scheme Glider-Watch \
  -destination 'generic/platform=watchOS Simulator' build
xcodebuild -project Glider.xcodeproj -scheme Glider-TV \
  -destination 'generic/platform=tvOS Simulator' build
```

From the project root, `Tools/testflight.sh iOS` uploads the iPhone, iPad
and Apple Watch build to TestFlight. For Apple TV, use
`GLIDER_SIGN_ON_EXPORT=1 Tools/testflight.sh tvOS` to sign at export.
Both require the team's signing credentials. See the
[TestFlight runbook](docs/operations/RUNBOOK.md#internal-testflight-requires-explicit-approval).
`Tools/notarize.sh` produces a notarized macOS zip.

## Regenerating game assets

The bundled game assets are extracted from the original releases and committed to
the repo, so this step is only needed when changing the pipeline:

```bash
git clone https://github.com/softdorothy/GliderPRO Reference/GliderPRO
git clone https://github.com/softdorothy/Glider4   Reference/Glider4
python3 -m venv Tools/.venv
Tools/.venv/bin/pip install -r Tools/requirements.txt
Tools/.venv/bin/python Tools/extract_assets.py
```

This decodes the `Glider PRO.r` Rez file (PICT images → PNG, snd resources →
WAV), unpacks every BinHex'd classic house (data fork, custom art, sounds,
room-bounds resources), extracts the Glider 4 art/sound resources, and
re-cuts the Glider 4 sprites into PRO sheet layouts.

## Project layout

- `GliderApp/Sources/Engine` — the platform-agnostic game engine: house file
  I/O, physics, object behaviors, and a software renderer (CoreGraphics +
  Foundation only — compiled unchanged into both apps).
- `GliderApp/Sources/Shared` — the cross-platform shell layer: game
  session, sound/music playback, asset catalog, imported house library, saved
  games, high scores, controller/keyboard bindings, house explorer model, and
  settings.
- `GliderApp/Sources/SharedUI` — cross-platform SwiftUI components shared by
  macOS and iOS: paper-and-ink flight dialogs (`FlightPanel`), House Explorer
  map (`HouseExplorerView`), Glider 4 death/win/score-book screens
  (`Glider4ResultsViews`), open-file notice (`HouseOpenNotice`), and the
  in-app license viewer (`LicensesView`).
- `GliderApp/Sources/App` — the macOS shell: house picker, game screen,
  menu bar, key bindings.
- `GliderApp/Sources/iOS` — the iPhone and iPad shell: touch controls, control
  panels, house picker, Files-app import.
- `GliderApp/Sources/Editor` — the house editor (macOS only).
- `GliderApp/Sources/Console` — Apple Watch and TV menus, gameplay and controls.
- `GliderApp/GameAssets` — extracted art, sounds, and houses (committed).
- `GliderApp/Resources/Licenses` — bundled `GliderPRO-GPLv2.md` and
  `Glider4-MIT.txt` texts displayed in-app.
- `Tools/` — the Python asset-extraction pipeline and release scripts.
- `Reference/` — the original sources (git-ignored; clone as above).

See [AGENTS.md](AGENTS.md) for a deep dive into the architecture, the
porting conventions, and how the Glider 4 conversion works.

## Credits & licensing

Glider, Glider PRO, and all original artwork, sounds, and music are by
**John Calhoun**, originally published by Casady & Greene. The original
[Glider PRO](https://github.com/softdorothy/GliderPRO) sources include the
[GPLv2 license](GliderApp/Resources/Licenses/GliderPRO-GPLv2.md).
[Glider 4](https://github.com/softdorothy/Glider4) includes the
[MIT license](GliderApp/Resources/Licenses/Glider4-MIT.txt).

<!-- TODO(release): Confirm GPLv2 / App Store distribution permissions and third-party house rights before any public App Store submission. -->
