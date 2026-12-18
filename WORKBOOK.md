# Glider working record

Native Swift Glider PRO / Glider 4 for macOS, iPhone, iPad, Apple Watch and Apple TV. Engine behavior
is checked against the original C and Pascal under `Reference/`; build and
release commands are in `AGENTS.md` and `Tools/testflight.sh`.

## Apple TV — 2026-12-17

1.7 build 20261218001159: full-height rooms with a side score panel,
optional full-width play, house previews and remote navigation. See
[controls](docs/guide/platforms.md#apple-tv), [HD and 4K captures](evidence/2026-12-17/README.md)
and [TestFlight status](docs/progress/CURRENT.md#native-17).

## Web — 2026-12-18

The public [handbook](docs/README.md) covers all native platforms and
the browser, including [flight controls and scores](docs/guide/play.md),
[landscape screenshots](docs/guide/platforms.md#web) and the
[score server](docs/development/scores.md). High scores now shows
the global top 25 for each bundled house and a separate local board.

The [Glider 4 web update](docs/progress/WEB-QUALITY.md) opens on the
original color title with The House selected. Choose Houses to browse,
import or edit. Published to McChord.net from `5652a09`. The
[general preview](evidence/2026-12-18/web-link-preview.png) shows the
paper plane. [House previews](evidence/2026-12-18/web-link-slumberland.png)
show the name and starting room. Direct links:
[The House](https://mcchord.net/glider/?house=classic-the-house) and
[Slumberland](https://mcchord.net/glider/?house=pro-slumberland).

In [wide, short windows](evidence/2026-12-18/web-saved-title.png),
Continue and New game appear beside the title art.

The [flight bar](evidence/2026-12-18/web-flight-bar.png) groups
the room, score and supplies. See [portrait](evidence/2026-12-18/web-flight-phone.png)
and [landscape](docs/media/web-landscape.png) phone layouts.
Safari: [hold](evidence/2026-12-18/web-safari-hold.png) and
[release](evidence/2026-12-18/web-safari-release.png) a flight control.

The [web house builder](evidence/2026-12-18/web-builder.png):
[instructions](Web/README.md#build-a-house), [phone](evidence/2026-12-18/web-builder-phone.png)
and [expanded map](evidence/2026-12-18/web-builder-map.png). New entryways
open to the right. Starter vents are optional.

Houses → New house offers a [format choice](evidence/2026-12-18/web-house-format.png),
[touch placement](evidence/2026-12-18/web-touch-place.png) and an
[iPad layout](evidence/2026-12-18/web-builder-tablet.png). New Glider 4
houses link files automatically after each group of 40 rooms.

[Play or edit a house](https://mcchord.net/glider/). The browser uses
the same Swift engine and Mac editor model, compiled to WebAssembly.
See [Web/README.md](Web/README.md) for the build and browser tests and
[the runbook](docs/operations/RUNBOOK.md#web-deployment) for deployment.

## Version 1.7 — 2026-12-16

[GitHub release v1.7](https://github.com/amcchord/glider-mac/releases/tag/v1.7)
includes the notarized universal Mac app 1.7 (20261217021238) and the
mobile source changes. The follow-up [iOS TestFlight build](https://appstoreconnect.apple.com/apps/6787770089/testflight/ios)
1.7 (20261217023919) is in internal testing for iPhone, Duo and iPad.
Follow-up 1.7 uploads: iOS build 20261217031257 adds Apple Watch
(independent play, packaged with iOS); build 20261217031556 is for
Apple TV. See [controls](docs/guide/platforms.md#apple-watch) and [builds](docs/development/build.md).

See [current status](docs/progress/CURRENT.md), [quality checklist](docs/progress/QUALITY-1.7.md),
[implementation decisions](docs/progress/DECISIONS.md),
[release notes](docs/releases/1.7.md), [Duo captures](evidence/2026-12-16/README.md)
and [validation and rollback](docs/operations/RUNBOOK.md).

The Duo uses the actual window divisions and occlusions. A short book pane
must keep a playable room; the laptop scoreboard stays below the hinge even
with a keyboard. For Glider 4, check Pascal `Coordinate` for order of operations
and `SetRoomState` for persistent room changes. A held inventory action can
spend the item that was picked up on the same frame.

## Version 1.6 — 2026-12-08

Full-stack quality audit, engine fidelity fixes, Mac House Editor overhaul,
and iOS/iPad/iPhone Duo thumb-ergonomics redesign. User-facing changes and
tester instructions are in [the release notes](docs/releases/1.6.md).

[GitHub release v1.6](https://github.com/amcchord/glider-mac/releases/tag/v1.6)
contains the signed, notarized universal Mac app (`1.6 (20261209015641)`,
SHA-256 `29c79f2f828761a94baae33fd21e9ed9045eab5fdfe005e74db06ab2d08b5f1e`).
Mobile build **1.6 (20261209015751)** (`85337b58-77e2-43f0-8df9-9660444c12af`)
is `VALID / IN_BETA_TESTING` for internal TestFlight testers. External beta
review and public App Store submission were not requested.

## Since 1.5

In iPhone Duo laptop mode, the upper pane is entirely for the room. The
scoreboard, Pause, and touch controls use the lower pane.
[Simulator screenshot](evidence/2026-11-17/duo-laptop-fullscreen.png).
This change is not in TestFlight build 202611180015.

## Version 1.5 — 2026-11-17

The release pass started at `d1005fe`. The implementation, repeated findings,
and acceptance evidence are tracked in [the checklist](docs/progress/QUALITY.md)
and [the simulator captures](evidence/2026-11-17/README.md). User-facing
changes and tester instructions are in [the release notes](docs/releases/1.5.md).

[GitHub release v1.5](https://github.com/amcchord/glider-mac/releases/tag/v1.5)
contains the notarized universal Mac app. Mobile build **1.5 (202611180015)**
is valid and in internal TestFlight testing. External beta review and public
App Store submission were not requested. The next check is physical-device
play on the Duo, particularly thumb reach near the fold.

Use Xcode 27.1 or later for iPhone Duo. With local Xcode 27.2, install the
Duo-specific iOS 27.2 runtime in addition to the standard iOS runtime.
Device Hub changes the physical pose. The GitHub Duo workflow covers touch
and display behavior, plus keyboard regression tests on its companion iPad.

## Previous release — 2026-09-18

Version 1.4 improves iPad presentation and hardware keyboard support:

- The 512×322 room uses the largest whole physical-display-pixel multiple
  that fits. Touch gutters yield space to the artwork while keeping controls
  outside it with at least 44-point targets. The 11-inch iPad is now 4×;
  the current 13-inch iPad can use 5× (2.5 UIKit points per original pixel).
- Connecting a hardware keyboard hides touch pads and removes their reserved
  space. Disconnecting restores them and clears held input. Any space smaller
  than the next whole scale step stays letterboxed.
- A separate native status bar has complete numeric counters and score,
  clear labels, a 44-point pause button, and stacked layouts in narrow windows.
- Pause/help expose a keyboard editor with persistent mappings, collision
  swapping, and reset. iOS HID codes remain separate from Mac key bindings.

Verification: **91/91 macOS-hosted tests passed**. UI acceptance covers 8 tests
on iPad Pro 11-inch, 8 on iPhone 18 Pro (the large-text navigation helper was
corrected and that test rerun), and 2 layout/keyboard-mode tests each on iPad
mini and iPad Pro 13-inch. Runtime: iOS 27. Screenshots were inspected, and
raw room pixels were checked for uniform integer-size blocks. Evidence and
limitations: `evidence/2026-09-18/README.md` and `docs/progress/JOURNAL.md`.

Release Mac app built and signed successfully; `Glider.app` at the project
root and `~/Desktop/Glider.zip` contain the new build. Universal iPhone/iPad
**1.4 (202609181938)** uploaded through AustinLand's existing API key and is
confirmed **VALID / IN_BETA_TESTING** for internal TestFlight testers. Testing
notes are set. Build ID: `f909964a-a90c-459c-95a0-79b1a2a39440`.

Work started on `codex/ipad-pixels-keyboard` from `91b0d31`. The pre-existing
`Tools/glidertools/__init__.py` edit and concurrent App Store preparation
files are separate work and have been preserved. The latter adds a privacy
manifest to the generated build; that separate work was committed as `425d74e`,
after iPad implementation `687b06e`. Both are on `origin/main`.

Previous release: **1.3 (202609171404)**, implementation `07ffc1e`.
Next action: physical-device play-testing in TestFlight, especially keyboard
attachment/detachment and thumb comfort at the larger scale. External beta
review remains unsubmitted, matching the previous internal-testing workflow.
