# Glider for the web

The player runs the Swift game engine and Mac house editor model in
WebAssembly, with Canvas 2D and Web Audio adapters. The optional PHP
endpoint handles public scores only. IndexedDB stores imported houses, editable copies,
checkpoints and high scores per origin. Download an edited house before
clearing browser data. Unzip .glider-house packages to use them in the Mac app.

## Play and share

The title screen opens **Glider 4 → The House**. Press Enter to play.
Choose **Houses** or press ↓ to browse, open a file or create a house.
Use **Copy link** to share a bundled house. The query `?house=classic-the-house` or
`?house=pro-slumberland` selects that house on any static host. The
address bar follows the selection. Short names such as `?house=slumberland`
also work. On mcchord.net, shared links show the house name and a screenshot
of its starting room. The link opens the preview, never another player’s save.
Local files and edited copies have no public link.

Play starts the music. Adjust **Sound effects** and **Music** independently
in Sound or Pause. Zero mutes that channel. Levels are saved locally
when browser storage is available. Use the arrow keys or A/D to move,
Shift to energize, Space to fire and Escape or P to pause or resume.
Pause saves progress when possible. Choose Continue to return to it.

Choose **How to play → Keyboard** or **Pause → Keyboard** to assign
primary and alternate keys. Press Backspace to clear an alternate.
Escape always pauses. **Reset keys** restores the defaults.

Hold an arrow to steer. Your thumb can drift off the button without
changing direction. Use the other thumb on either Energy pad to boost
in that direction, or hold Fire to shoot. Lift to release. Tap the room
to pause.

In wide landscape phone windows, room and score sit above the left
pad. Pause and supplies sit above the right. The entire room stays
visible between your thumbs.

**High scores** opens from the title, Pause or results. **This browser**
keeps ten scores for the active house. On a PHP host, **Global top 25**
lets you browse all bundled houses. When a score qualifies, posting a
display name, score and room is optional. Earlier posts win ties. Local
houses, practice retries and editor tests never submit public scores.

## Build a house

Choose **Houses → New house** and select a format. Both start in a lit
entryway with an open right wall. Turn off **Add starter vents** for a
blank floor.

- **Glider PRO** supports multiple floors and 24 objects per room. Use
  the map to add a neighbor. You can open both adjoining side walls in
  one step. Link stairs or ducts to connect floors. Drag the starting
  glider to move it. New houses download as `.house` files.
- **Glider 4** starts at the left edge of room 1. Use **+ Room** to
  extend the row. Each room has 16 object slots plus flying hazards.
  Fly through the open right wall of the final room to finish. Each
  `.glider4` file holds 40 rooms. Room 41 starts a linked file; the
  builder supports 328 rooms in total. Download saves multiple parts
  together in a ZIP. Reopen the ZIP or select all parts together. Keep
  the filenames unchanged. Edits to original houses with custom data or
  existing scores still use the converted `.glider-house` ZIP.

Choose **Expand map** (the map icon on smaller screens) to search by room name or number, zoom or fit the
whole house. Select a room to edit it. Cyan lines join matching openings;
orange marks show open walls without a matching passage.

In **Add**, drag a picture into the room or tap an object and then tap
where it belongs. Drag an existing object to move it. The magnifier
shows the landing point. Release to commit one undo step. Tap the arrows
in **Object** to move one pixel at a time. Glider 4 vents and stairs
move horizontally only. With a mouse, click a tool to insert at its
default position or drag to place. **Test room** starts a flight in the
current room; pause and choose **Editor** to return.

## Build from the repository or the source archive

Run at the directory containing GliderApp and Web. Requires Node.js 24+
and matching Swift 6.4.4 compiler and WebAssembly SDK. On macOS, use the
official Swift.org downloads. Verify the package signature and SDK digest
before expanding into a fresh local directory:

    mkdir -p DerivedData/WebSDK
    curl -fL https://download.swift.org/swift-6.4.4-release/xcode/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE-osx.pkg -o DerivedData/WebSDK/swift.pkg
    pkgutil --check-signature DerivedData/WebSDK/swift.pkg
    pkgutil --expand-full DerivedData/WebSDK/swift.pkg DerivedData/WebSDK/swift
    curl -fL https://download.swift.org/swift-6.4.4-release/wasm-sdk/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE_wasm.artifactbundle.tar.gz -o DerivedData/WebSDK/wasm.tar.gz
    shasum -a 256 DerivedData/WebSDK/wasm.tar.gz

Expected SHA-256: 01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734

    tar -xzf DerivedData/WebSDK/wasm.tar.gz -C DerivedData/WebSDK
    npm ci --ignore-scripts --prefix Web
    bash Web/build.sh
    node Web/check.mjs
    python3 -m http.server 8767 --bind 127.0.0.1 --directory DerivedData/Web/site

Alternatively set SWIFTC to the compiler executable and WASI to the
wasm32-unknown-wasip1 SDK directory relative to the project root.
Open http://127.0.0.1:8767/ in a current browser. Use localhost or HTTPS.
To test with the server running:

    Web/node_modules/.bin/playwright install chromium webkit
    npm --prefix Web test

The build writes the player and optional scores.php to DerivedData/Web/site.
Serve that folder at a URL ending in a slash, including the source archive.
To test another deployment set GLIDER_URL to its full URL with trailing slash.
The shell can be repacked with npm --prefix Web run pack after JS/CSS changes.

## House link previews

Static servers use index.html and show the general Glider card. For per-house
cards, serve the packed index.php as the directory index and include previews/.
Omit index.html if the server would prefer it over PHP. The handler matches
only catalog entries. Unknown links keep the general card.

Each PNG shows the starting room selected by the game, which is not always
room 1. For houses that start in darkness, use the library's lights-on view.
To refresh the images from a packed build with Playwright Chromium installed:

    node Web/capture-previews.mjs
    npm --prefix Web run pack

Run `node Web/check-previews.mjs` against the PHP server below or set
`GLIDER_URL` to check another deployment. This reads pages and images only.

## Global score server

For a local board, stop the static server. Use PHP 8.3+ with PDO SQLite.
Keep the database outside the site and set the same location for the
CLI and server processes:

    mkdir -p -m 700 DerivedData/Web/local-scores
    export GLIDER_SCORE_DB="$PWD/DerivedData/Web/local-scores/scores.sqlite"
    php DerivedData/Web/site/scores.php init
    php -S 127.0.0.1:8767 -t DerivedData/Web/site

`node Web/check-scores.mjs` tests a separate temporary database on
loopback. The static server supports local scores only. For API details
and hosting notes, see the [score guide](https://github.com/amcchord/glider-mac/blob/main/docs/development/scores.md).

## Credits

Glider PRO and Glider 4 by John Calhoun, originally published by Casady &
Greene. Adapted for the web by Austin McChord.
This modified Swift and browser port (December 2026) includes
the original artwork, sounds and houses. The title screen uses Glider 4
PICT 210 with the folding guides from PICTs 140 and 141. The flight mask
and idle planes follow G-IdleUtils.p. Glider PRO and this port are
distributed under GPLv2, without warranty; Glider 4 under MIT. See
GliderApp/Resources/Licenses. The browser bundle uses fflate (MIT).
The Swift compiler and SDK are separate toolchain downloads.
