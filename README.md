# Glider for Mac

A native macOS remake of John Calhoun's classic Macintosh game **Glider PRO**,
built in Swift from the original GPL sources, with the original artwork,
sounds, and all the classic houses.

Fly a paper airplane through the rooms of a house, riding air vents, dodging
darts and balloons, collecting stars.

![Slumberland](GliderApp/GameAssets/Images/1000.png)

## Features

- **Plays the classic Glider PRO houses** — Slumberland, Teddy World,
  Davis Station, Art Museum, and the rest of the GPL release are bundled,
  complete with each house's custom artwork and sounds.
- **Pixel-faithful engine** — the physics, object behaviors, collision rects,
  and drawing code are ported line-by-line from the original C source
  (`Reference/GliderPRO`), running at the original 30 fps timing on a crisp
  integer-scaled 512×342 screen.
- **Original file format** — houses are read and written byte-for-byte
  compatible with the classic house format, verified by round-trip tests
  against all 22 bundled houses.
- **Built-in house editor** — room canvas with drag placement, an object
  palette with all ~100 object kinds, an inspector for object properties and
  switch/transport links, a house map, and one-click "Try Out" playtesting.
- **Glider 4.0 houses, sights and sounds** — all 22 original Glider 4 houses
  (*The House*, *House of the Rising Sun*, ...) are bundled and convert to
  the PRO engine on the fly, carrying the Glider 4-era room backgrounds,
  object artwork, sound effects, and looping music with them.

## Controls

| Key | Action |
| --- | --- |
| Left / Right arrows | Tilt and glide |
| Down arrow | Battery boost / helium |
| Space or Up arrow | Fire rubber band |
| Tab or Escape | Pause |

## Building

Requires Xcode 15+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```bash
cd GliderApp
xcodegen generate
xcodebuild -project Glider.xcodeproj -scheme Glider build
```

The built `Glider.app` is fully self-contained — all art, sounds, and houses
are inside the bundle.

## Regenerating game assets

The original resources are extracted from the GPL source releases:

```bash
git clone https://github.com/softdorothy/GliderPRO Reference/GliderPRO
git clone https://github.com/softdorothy/Glider4   Reference/Glider4
python3 -m venv Tools/.venv
Tools/.venv/bin/pip install rsrcfork pillow
Tools/.venv/bin/python Tools/extract_assets.py
```

This decodes the `Glider PRO.r` resource file (PICT images to PNG, snd
resources to WAV) and unpacks every BinHex'd classic house — data fork,
custom art, sounds, and room-bounds resources — into
`GliderApp/GameAssets/`.

## Project layout

- `GliderApp/Sources/Engine` — platform-agnostic game engine (house file
  I/O, physics, object behaviors, software renderer). No AppKit; ports to
  iOS unchanged.
- `GliderApp/Sources/App` — macOS shell: house picker, game screen,
  sound playback, saved games.
- `GliderApp/Sources/Editor` — the house editor.
- `Tools/` — Python asset-extraction pipeline.
- `Reference/` — the original GPL sources (not part of the app).

## Credits

Glider, Glider PRO, and all original artwork and sounds are by
**John Calhoun**, originally published by Casady & Greene, and released
under the GPL at [softdorothy](https://github.com/softdorothy). This remake
is a tribute to one of the all-time great Mac games.
