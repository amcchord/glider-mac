# Web game audit — December 17, 2026

Scope: the browser shell, not game physics.
[Build and test instructions](../../Web/README.md).

## Color title — 2da5164

Replaced the striped window treatment with Glider 4's original 640 × 342
title composition. The house chooser, editor, HUD, controls and dialogs
now use a black background, fine blue outlines and blue or white text.
The title keeps the current house and Play or Continue visible. Open
Houses for the searchable list, room previews and file tools.

[Desktop](../../evidence/2026-12-17/title-desktop.png) ·
[Phone](../../evidence/2026-12-17/title-phone.png) ·
[Landscape](../../evidence/2026-12-17/title-landscape.png) ·
[Pause](../../evidence/2026-12-17/title-pause.png)

Checked the title and saved-game controls at widths from 320 to 1280 px.
Fixed a clipped Continue label on tablets, moved the landscape house
list beside the preview, and restored the editor's drag overlay. Added
checks for title art size, reduced motion, preserving the selected
house and fitting Continue. Playwright on the local and public sites:
40 passed and two deliberate skips on each. The bridge checks and
source archive integrity passed.

## Initial audit and fixes — 212fc19

1. **Starting a game.** The site opened Slumberland and buried the original
   house below 21 PRO entries. The plain URL now opens the linked 63-room
   Glider 4 house, The House. Glider 4 comes first. Selecting a house
   reveals its preview; play waits for a deliberate action. Continue takes
   priority when a save exists. New game asks for confirmation.
2. **Sharing.** A copy of the old page URL always opened the same house.
   Copy link and the address bar now use stable catalog IDs. The lookup
   also accepts names and short slugs. No input becomes a download path.
   Unknown names fall back with a message. A share URL omits unrelated
   query data, local IDs, checkpoints and scores. A selected text field
   replaces automatic copying when the clipboard is unavailable.
3. **Presentation.** Replaced the modern card layout with striped title
   bars, beveled controls, a dithered desktop and the supplied Glider 4
   sprites and mask. The HUD follows the separate name, score and supply
   panels in Pascal's DrawHeadline. Original room coordinates, exits and
   controls remain independent of the HUD. Small low-density previews
   average 2 × 2 source pixels to reduce wallpaper aliasing.
4. **Sound.** A single mute used to disable both music and effects.
   Separate gain controls default to 55% music and 80% effects. The browser
   starts audio after input, not on page load. The library and Pause share
   settings and offer short previews. Zero persists as mute. Pausing
   preserves the segment offset rather than restarting the room theme.
   A stalled device clock exposed an intermittent restart; pause and
   segment scheduling now use the same monotonic time base.
5. **Interruptions and input.** Pause shows the house, room, score and
   actual save status. Resume gets focus. Restart requires confirmation.
   P, Escape and gamepad Start can resume. Search and room browsing no
   longer discard keyboard focus on redraw. Rotating or leaving a game
   clears held inputs. A failed download keeps the current game playable;
   an older request cannot replace a newer selection.
6. **Screen size.** In short landscape windows Play was below the preview,
   off screen. The actions now sit alongside the preview. Checked the
   library, play and pause states at phone, tablet and desktop sizes.
   [Desktop library](../../evidence/2026-12-17/web-library.png) ·
   [320 px phone](../../evidence/2026-12-17/web-small.png) ·
   [Landscape picker](../../evidence/2026-12-17/web-landscape.png) ·
   [Touch controls](../../evidence/2026-12-17/web-flight.png) ·
   [Pause](../../evidence/2026-12-17/web-pause.png).
7. **Loading.** The engine and shared art now start loading alongside
   the catalog. A preload experiment issued duplicate requests on WebKit;
   a shared promise brought the observed request count back to one per
   asset in Chromium and WebKit. PRO links do not fetch classic.zip.
   HUD text changes only when its value changes.

## Verification

- Swift 6.4.4 WASI build, 32 playable houses / 4,756 rooms. All 22 PRO
  data files round-tripped byte for byte, including the empty template.
  The bridge checks also passed for undo, redo, linked-house export and
  checkpoint resume.
- Playwright: 37 passed. The full 32-house sweep ran on desktop Chromium,
  with two deliberate skips on the WebKit phone and tablet projects.
  Covered file drops, editor round trips, local privacy, blocked storage,
  stale and failed loads, keyboard focus, links, clipboard fallback, saves,
  restart cancellation, volume isolation and persistence. Nine additional
  audio repeat runs passed after the clock fix.
- The audio tests observe decoded samples, source offsets and connected
  gains. They do not measure speaker output. Browser emulation does not
  verify simultaneous physical touches, Bluetooth gamepads or device
  audio interruptions. Test those on hardware, along with mobile file
  downloads. After deployment, the same suite passed on the public site
  (37 passed, two deliberate mobile skips). Hardware checks remain open.
