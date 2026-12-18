# Glider implementation decisions

## December 16, 2026 — 1.7

**One TestFlight record for iOS, Watch and TV.**
Glider-Watch runs without the phone but is packaged as a
companion in Glider-iOS. Keep their version and build numbers identical.
Glider-TV uses its own archive with the same root bundle ID. This keeps
the existing testers and avoids creating a second app record. Do not
switch back to WKWatchOnly unless distributing a separate Watch-only app.

**Duo layouts follow window regions.** Closed and fully open windows can
both have no division. A horizontal division reserves the upper pane for
the entire raster, with independent horizontal and vertical scaling. This
is the one exception to normal aspect fit. Put the instruments and Pause
on the lower pane even without pads. For book panes, measure the usable
space after occlusions and choose rows by available width and height.
Avoid hardware names and aspect-ratio guesses. Revisit these rules if
window divisions change or hardware testing reveals reach problems.

**Classic input and state follow Pascal.** The imported sidecar describes
authored geometry and initial conditions. The current house owns changes
made during a flight. Do not reapply the sidecar's air-out condition or
reward amounts on every room entry. For normal flight, apply Fire then
Energize after the pickup search. Keep PRO's input order independent.
Change these rules only with original-source evidence and frame tests.

**Linked-house recovery must be unambiguous.** Resolve an import from any
part, check that the selected file belongs to the chain, and reject missing
or cyclic links. Rebase older standalone Part 2 saves only when the complete
suffix matches. Do not use a shared room title alone to transfer a save.
Keep original progress and don't overwrite a newer save. The 328-room
limit is specific to classic conversion into packed signed links; it is
not a cap on PRO houses.

## 2026-12-17 — Browser runtime

Compile the existing Swift engine, house codecs and editor model for
WASI rather than maintaining JavaScript versions of physics or file formats.
Canvas and Web Audio replace native frameworks. Use an isolated instance
per loaded house and no file, network or environment access from WASM.
Trade-off: a 3.7 MiB compressed engine and a matching Swift SDK at build time.
Reconsider if browser memory or cold-start measurements require it.

Static per-house archives allow hosting under a path without a backend.
Keep imports, editable copies, scores and checkpoints in browser storage;
downloading a house is the portable backup. Preserve converted Glider 4
metadata and overrides in a ZIP instead of losing data in a raw PRO export.
Do not add uploads or accounts without a separate request.

## 2026-12-17 — Apple TV play area and menus

Use the whole screen height. A 512 × 322 room on a 16:9 display leaves
about 10.6% of the width free. Consolidate that space into one readable
score and inventory panel. Avoid both zoom cropping (hides exits) and
overlay labels (hide hazards). Full screen is an explicit, persistent
alternative: stretch horizontally and move all instruments to Pause.
Both use the same engine coordinates and nearest-neighbor presentation.

TV and Watch keep separate menu views. TV waits for confirmation even
when the author left the opening message blank. Play/Pause in the
library bypasses that step, preferring the checkpoint. Render previews
on an isolated actor without GameSession initialization, sound, saves
or score-board writes. Cache opening rooms by URL, never checkpoints.

## 2026-12-17 — Browser links and audio

Share only catalog IDs through the house query parameter. Resolve against
houses.json; never fetch an arbitrary URL. Replace the current history
entry on selection so browsing many houses does not trap Back. No house
parameter means The House. Keep the launch explicit to respect audio
activation and existing checkpoints. Independent gain nodes let a player
silence effects without muting music. Keep preferences separate from the
game's stereo switch state. Use the same clock for the room melody,
pause offset and pulse timing even if the audio output stalls.

## 2026-12-17 — Web title screen

Use the Glider 4 color title itself as the launch screen. Keep the
512 × 342 artwork and both 64-pixel folding guides together. Place
interactive controls outside the artwork so the original proportions
survive resizing and the buttons stay usable. Houses opens the library
and editor tools. Keep the tips and planes static under Reduce Motion.
Ship the original decoded images in both the site and source archive
so a rebuild needs no local reference checkout.

## 2026-12-18 — Glider 4 authoring

Keep authored Pascal records in the web bridge. Convert them with the
existing importer for previews and play. Synthetic lights, stair triggers
and final exits belong only in the runtime. Recreate the forward and
first-file links every 40 rooms; the engine supports 328 rooms in a chain.
Only use native editing on reimport when the source records can round-trip
without losing data. Preserve the existing converted ZIP workflow for
other imports. Revisit if the native writer gains support for custom art,
scores or arbitrary part boundaries.

## 2026-12-18 — Public scores and landscape play

Keep the game client-side. A same-origin PHP endpoint with PDO SQLite
can use the host’s existing stack without a new service. Keep its state
outside the release tree so swaps and rollbacks preserve boards. Only
catalog IDs qualify. No accounts, private house uploads, checkpoint
uploads or automatic publication. Ranking is transactional; signed
tickets reduce duplicates but do not attest to client gameplay. Revisit
if competition requires server-side replay verification.

In wide, short touch windows, put the instruments above the pads instead
of shrinking or cropping the room. Both use the same safe-area container.
Use the horizontal bar in taller windows. Keep the same keyboard defaults
and use separate browser storage for primary and alternate keys.

## 2026-12-18 — House link previews

Keep existing `?house=` links. Clients that fetch only HTML cannot use
titles or images set by app.js. The packer builds each card from the
catalog and a captured starting room. PHP selects a page by catalog ID
without rendering a room or reading saves or scores. Use the library’s
lit view for dark entrances. A static host can still serve the general
card. Revisit the dispatch step if hosting moves away from PHP.

## 2026-12-18 — Safari flight controls

Use a non-passive touch start on flight pads and track the original
pad by touch identifier. Pointer capture alone did not stop Safari
from selecting button text on a long press. Reconcile remaining fingers
on start, end and cancel, even outside the pad. Use pointer capture for
mouse, pen and pointer-only browsers. Keep selection restrictions inside
the flight surface, away from dialogs and the editor.
