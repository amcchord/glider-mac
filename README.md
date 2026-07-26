# Glider for Mac & iPhone

A native remake of John Calhoun's classic Macintosh games **Glider PRO**
and **Glider 4.0**, built in Swift from the original GPL sources, with the
original artwork, sounds, music, and every classic house. It ships as a
macOS app and a landscape iPhone app that share one engine.

Fly a paper airplane through the rooms of a house — ride the updrafts from
vents and candles, dodge darts, balloons and paper-shredders, flip switches,
duct between rooms, and collect the stars.

![Slumberland](GliderApp/GameAssets/Images/1000.png)

## Highlights

- **All 22 classic Glider PRO houses** — Slumberland, Teddy World, Davis
  Station, Art Museum, and the rest of the GPL release, complete with each
  house's embedded custom artwork and sounds.
- **All 22 original Glider 4.0 houses** — *The House*, *House of the Rising
  Sun*, *Mad House*, and friends, converted on the fly to the PRO engine
  while keeping their 1991-era room backgrounds, object artwork, sound
  effects, and the accelerating duh-dum music.
- **A pixel-faithful engine** — physics, collision rects, object behaviors,
  and drawing code ported line-by-line from the original C source, running
  at the original 30 fps timing on a crisp nearest-neighbor 512×342 screen.
- **The original music** — the Glider PRO theme is sequenced from the same
  seven sound segments the original chained together, and room-to-room
  movement steers the score exactly like `SetMusicalMode` did.
- **Byte-exact house files** — houses are read and written in the original
  binary format, verified by round-trip tests against every bundled house.
  Houses built here open in real Glider PRO and vice versa.
- **A built-in house editor** — live room canvas with drag placement, a
  palette of ~100 object kinds, an inspector for object properties and
  switch/transport links, a clickable house map, and one-click "Try Out"
  playtesting from any room.
- **Modern conveniences** — saved games, per-house best scores, pause,
  music/airflow toggles, and remappable keys.
- **An iPhone version** — the same engine and houses on a landscape,
  full-screen iPhone app with multi-touch tap-zone controls, themed
  side panels that double as the control legend, and house import from
  the Files app. Distributed to testers via TestFlight.

## Controls

| Key | Action |
| --- | --- |
| Left / Right arrows | Tilt and glide |
| Down arrow | Battery boost / helium |
| Space | Fire rubber band |
| Tab or Escape | Pause |

Remap the four gameplay keys via **Options ▸ Controls…** (⌘⇧K). Music
(⌘⇧M) and the classic Show Airflow overlay (⌘⇧A) also live in the Options
menu.

On iPhone (held horizontally), each thumb gets a pad on the screen edge
next to it. Each edge has three separate controls:

| Zone | Action |
| --- | --- |
| Left edge, middle (hold) | Back / glide left |
| Right edge, middle (hold) | Forward / glide right |
| Left or right edge, upper area (hold) | Fire rubber bands |
| Left or right edge, lower area (hold) | Battery boost / helium |
| Center (tap) | Pause / resume |

A movement hold sets the direction for either energize button, so the
other thumb can boost without interrupting movement. If no movement is
held, an energize button boosts toward its own side. A thumb stays bound
to the control where it began even if it drifts inward. The controls are
drawn over the panels beside the game screen and light up while held.

## Building

Requires Xcode 15+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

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

The iPhone app builds from the same project:

```bash
xcodebuild -project Glider.xcodeproj -scheme Glider-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

`Tools/testflight.sh` archives the iOS app and uploads it to App Store
Connect for TestFlight distribution (requires the team's signing
credentials); `Tools/notarize.sh` produces a notarized macOS zip.

## Regenerating game assets

All game assets are extracted from the GPL source releases and committed to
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
  session, sound/music playback, asset stores, saved games, settings.
- `GliderApp/Sources/App` — the macOS shell: house picker, game screen,
  menu bar, key bindings.
- `GliderApp/Sources/iOS` — the iPhone shell: touch controls, control
  panels, house picker, Files-app import.
- `GliderApp/Sources/Editor` — the house editor (macOS only).
- `GliderApp/GameAssets` — extracted art, sounds, and houses (committed).
- `Tools/` — the Python asset-extraction pipeline.
- `Reference/` — the original GPL sources (git-ignored; clone as above).

See [AGENTS.md](AGENTS.md) for a deep dive into the architecture, the
porting conventions, and how the Glider 4 conversion works.

## Credits

Glider, Glider PRO, and all original artwork, sounds, and music are by
**John Calhoun**, originally published by Casady & Greene, and released
under the GPL at [softdorothy](https://github.com/softdorothy). This remake
is a tribute to one of the all-time great Mac games.
