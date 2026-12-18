[Handbook](../README.md) · [Engine](engine.md) · [Server](scores.md)

# Build and test

Clone the repository and work from its root. The art, sounds, music and houses are already checked in. Neither build needs a checkout of the original games.

```sh
git clone https://github.com/amcchord/glider-mac.git
cd glider-mac
```

## Native apps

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

Run those commands from `GliderApp/`. Use `xcrun simctl list devices available` to find installed models if a destination doesn’t exist. For development in Xcode, open the generated `Glider.xcodeproj`, select the scheme and choose Run. Set your own signing team and unique bundle identifiers for physical hardware. A simulator build does not publish an app.

**After adding or removing a Swift source file**, rerun `xcodegen generate`. Change [project.yml](../../GliderApp/project.yml), not the generated Xcode project. Use [the simulator checklist](../operations/RUNBOOK.md) to check orientation, input, folds and TV safe areas.

## Browser

From the **repository root**, follow the [Swift 6.4.4 and WebAssembly SDK setup](../../Web/README.md#build-from-the-repository-or-the-source-archive) first. Use Node 24 or newer.

```sh
npm ci --ignore-scripts --prefix Web
bash Web/build.sh
node Web/check.mjs
python3 -m http.server 8767 --bind 127.0.0.1 --directory DerivedData/Web/site
```

Open [the local site](http://127.0.0.1:8767/). A file URL won’t work: the browser needs to fetch the engine and house archives. With the server running, open a second terminal at the repository root:

```sh
Web/node_modules/.bin/playwright install chromium webkit
npm --prefix Web test
```

- Changed HTML, JS or CSS? Run `npm --prefix Web run pack` and reload.
- Changed Swift? `bash Web/build.sh check` type-checks; `bash Web/build.sh` replaces the compiled module and repacks.
- Testing global boards? Use the [isolated PHP checks](scores.md#local-test). A static server can’t process posts.
- Changed a sample house? Check the generated `houses.json` and try both the preview and actual play. Reopen any exported ZIP.

## Choose a regression test

| Change | Check |
| --- | --- |
| House reader or writer | `HouseFileTests`: compare every bundled PRO house byte for byte |
| Physics or collisions | `GameplayTests`, `Glider4PlaytestTests` and a focused sequence of `stepFrame()` calls |
| Glider 4 data or conversion | `Glider4ImportTests`, including Monty Hall’s third intake |
| Rendering | `RenderTests`; inspect the emitted `/tmp/glider-*.png` files |
| Touch layout | `TouchZoneTests`, then `GliderMobileUITests` on the iOS scheme |
| Web input, editor or persistence | `node Web/check.mjs` and the Playwright suite |

## Regenerate game assets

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

Run the extraction commands from the repository root. Review the resulting asset diff before committing. Keep per-house images and sounds alongside their original data.
