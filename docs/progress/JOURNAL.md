# Development journal

## 2026-09-15 — Native iPad and Glider 4 fidelity release

Repository/control checkout: `Glider`, `main`; baseline `0b4a4b1`.
User authorized implementation and TestFlight upload. The unrelated pre-existing
`Tools/glidertools/__init__.py` edit is preserved and excluded from this release.

Implemented:

- Universal iPhone/iPad app. Native portrait, landscape, and narrow-window
  tablet geometry keeps controls outside the original-aspect-ratio room.
- Searchable house picker, linked-house continuation deduplication, native
  scoreboard pause button, adaptive menus, and confirmed save feedback.
- Pausing clears input; gameplay presses no longer accidentally dismiss
  pause or discard game-over/continue/high-score choices.
- Original Pascal object rectangles retained in converted-bundle metadata:
  intake openings, invisible rewards/exits, fan airflow, guitar strings,
  shredder mouths and initial states, stairs, and last-duct arrival choice.
- Pascal enemy spawns, timers, speeds, full-sprite exit bounds, 16-enemy
  capacity, shot-fall velocity/score, and non-consuming multi-hit bands.
- Original room-edge thresholds, floor margin, fan-facing preservation,
  and power-switch cooldown. Airflow redraws preserve active game state.
- Save upgrade retains progress but adopts corrected conversion structure
  and initial state. Correct top-origin game-over glyph crops and timing.

Source references: `G-PlayUtils.p` (ExtractEventRects, ResetAnimate),
`G-PlayActive.p` (HandleBand, MoveAnimates, SearchRects, toggleIt),
`G-PlaySetUp.p` (GameOver), and existing PRO C regression coverage.

Validation:

- Scoped engine/import/control tests passed during development.
- Final consolidated `Glider` macOS test run: **81 passed, 0 failures,
  0 skipped**; `Test-Glider-2026.09.15_22-25-26--0400.xcresult` in Xcode
  DerivedData. Includes byte-exact house round trips, random gameplay fuzz,
  original-source fidelity, high-score/practice, and explorer tests.
- `Glider-iOS` simulator build passed on iOS 26.5 / Xcode 27.0.
- Inspected native iPhone 17 Pro and iPad mini/11-inch/13-inch screenshots,
  including gameplay, house picker, pause, and corrected game-over screen.
  Landscape and narrow-window touch geometry have automated coverage.
  Simulator windowing mode refused programmatic rotation, so landscape
  tablet screenshots remain unverified (portrait and phone landscape checked).
- `git diff --check` passed.

Limits: no physical-device thumb-reach or Bluetooth controller testing in
this pass. G4 animation art still uses the existing converted PRO sheet
layouts (including six balloon flight frames); this is not a claim of a
complete bit-for-bit audiovisual emulation. Thermostat persistence on room
reentry remains a future source-audit item.

Release outcome: implementation commit `89ef59c5b6860cc6ead72e3dc7b01e59e7808fc7`
pushed to `origin/main`. `Tools/testflight.sh` successfully archived and
uploaded **1.2 (202609160230)** on 2026-09-15 at 22:31 EDT. Apple reported
“Upload succeeded” and “Uploaded package is processing”; export exited 0.
Archive metadata confirms bundle `com.mcchord.glider`, version 1.2, arm64,
and device families 1 (iPhone) and 2 (iPad). TestFlight availability still
depends on Apple's processing/distribution workflow; not claimed ready yet.

The preceding archive is retained at `dist/Glider-iOS-pre-1.2.xcarchive`;
rollback is selecting the prior TestFlight build or rebuilding baseline code
with a fresh build number. No production backend or public App Store release
was changed. Next action: user TestFlight playtesting, particularly landscape
tablet handling and physical controller input.

## 2026-09-17 — Paper-and-ink mobile dialogs

Repository/control checkout: `Glider`, `main`; baseline `4f68daa`.
User authorized mobile UI cleanup, GitHub updates, and TestFlight upload.
The unrelated `Tools/glidertools/__init__.py` edit is preserved and excluded.

Implemented version 1.3:

- `SharedUI/FlightPanel.swift` supplies warm paper surfaces, ink typography,
  amber accents, ruled dividers, and custom 44-point buttons. Dialogs respect
  safe areas and the keyboard; long/large text scrolls below a fixed header.
- `iOS/MobileFlightMenus.swift` owns welcome, pause, flight-school help,
  score/results, end-run, and practice-confirmation panels. Actions are
  ordered by importance, save feedback is explicit, and ending/continuing
  explains its consequences before committing. The Glider 4 death animation
  remains, with a quieter two-action footer opening results or practice.
- High scores use readable ruled rows on mobile; qualifying pilot names
  save as typed. `GameSession` blocks hardware phase actions while secondary
  panels, the map, or name editing own input.
- Import failures offer a retry and useful recovery guidance, without
  changing saved flights. The OS file picker deliberately stays native.
  The shared house-map header matches the paper theme.
- Added `FlightMenuTests` and simulator `FlightPanelUITests`; UI tests retain
  screenshots, rotate iPads, exercise large text and software keyboard entry,
  and check save/end-run/practice/back-navigation flows.

Validation during implementation: all **84 macOS-hosted tests passed**, no
failures or skips (`Test-Glider-2026.09.17_07-41-09--0600.xcresult`). This includes
the byte-exact house round trips and existing gameplay/fidelity regressions;
no engine physics changed. Initial phone tests exposed a large-text header
that left too little content height; compact headers fixed this and the
follow-up phone suite passed 5/5. iPad mini passed 4/4 presentation tests,
including real portrait and landscape rotation (unlike the earlier release).
An additional iPadOS 27 simulator run stalled during test teardown and was
stopped; it is not counted as a completed validation. Final verification uses
the installed 26.5 runtime and will be recorded with the release outcome.

Limits: simulator validation, not physical-device/VoiceOver user testing.
No production backend or public App Store release is in scope. Next action:
finish final UI verification, push the implementation, preserve the 1.2
archive, and upload the universal 1.3 build using `Tools/testflight.sh`.

Keyboard review found that retaining the full results menu above a landscape
phone keyboard crowded the name field. Editing now focuses the panel on the
name and Done action. A first implementation exposed focus loss when
`ViewThatFits` exchanged fitted and scrolling copies; a single measured
scroll view now preserves field identity and focus. The focused name-entry
test passes with the software keyboard visible, and asserts that the field
is above the keyboard and Done is reachable. Return and Done both restore
results without restarting the flight. Screenshots confirm the final layout.

Final acceptance after these refinements:

- `Glider`: **84 passed, 0 failed, 0 skipped**, result bundle
  `Test-Glider-2026.09.17_08-01-19--0600.xcresult` in Xcode DerivedData.
- `Glider-iOS`: **5 tests passed on each of 2 devices (10 runs)**, no failures
  or skips, iPhone 17 Pro and iPad Pro 13-inch on 26.5. Result bundle:
  `DerivedData/FlightPanels/AcceptanceUI.xcresult`. Tests include visible
  keyboard geometry, Return and Done, portrait/landscape, and accessibility XL.
- Inspected rendered panels and keyboard states; selected screenshots in
  `evidence/2026-09-17/`. Earlier iPad mini checks passed 4/4.
- `git diff --check` passed. Prior version 1.2 archive validated and moved to
  `dist/Glider-iOS-pre-1.3.xcarchive` before release packaging.

Release outcome: implementation commit
`07ffc1e647ea21434d4667041845800204e87dfe` pushed to `origin/main`.
`Tools/testflight.sh` archived and uploaded **1.3 (202609171404)** on
2026-09-17 at 08:06 MDT. Apple reported “Upload succeeded”; export exited 0.
Archive metadata confirms version/build and device families 1 (iPhone) and
2 (iPad). TestFlight availability remains subject to Apple's processing and
distribution workflow; upload acceptance is confirmed, availability is not.

The preceding 1.2 archive remains at `dist/Glider-iOS-pre-1.3.xcarchive`.
Rollback is selecting the previous TestFlight build or rebuilding the prior
commit with a fresh build number. Simulator devices booted for this review
were returned to their initial shutdown state. The only remaining unrelated
working-tree edit is `Tools/glidertools/__init__.py`. No production backend
or public App Store listing changed. Next action: physical iPhone/iPad user
testing through TestFlight after processing, including VoiceOver usability.

## 2026-09-18 — Retina iPad layout and keyboard controls (1.4)

User requested a larger, cleanly scaled iPad game, a repaired status bar,
customizable keyboard controls, and new TestFlight builds via AustinLand.
Follow-up clarified physical Retina pixels and automatic fullscreen artwork
when a keyboard is attached. Work started from `91b0d31` on
`codex/ipad-pixels-keyboard` in the project checkout.

`TouchLayout` now separates the original 512×322 room from a native status
bar, floors scale in physical screen pixels, and aligns origins to that grid.
The follow-up sizing pass lets the room claim space before sizing touch pads:
4× at 2420×1668 and 5× at 2752×2064. Keyboard presence uses GCKeyboard's
initial state, connection/disconnection notifications, and foreground refresh.
It hides the pads, removes their layout reservation, and clears held input.
The next scale step never crops or stretches the art. Small windows stack
status rows, and phones retain aspect-fit rooms with a 44-point header.

The status bar protects numeric widths, including a nine-digit score stress
case. Keyboard settings persist USB HID codes separately from Mac mappings;
assignments replace aliases and swap conflicting controls instead of leaving
an action unbound. Pause/help include a hardware-key capture editor and reset.
Reserved menu keys and secondary-panel input gating remain. Gameplay reclaims
its responder after menus. No engine physics or original artwork changed.

Acceptance:

- Final full macOS-hosted suite: **91 passed, 0 failed**, bundle
  `DerivedData/iPadMac/FinalAcceptance.xcresult`. Earlier expanded-layout
  tests caught touching control/game boundaries; a four-point gutter fixed
  them. All 23 focused layout/mapping tests also passed before the full run.
- iPad Pro 11-inch: **8/8 UI tests passed**, `AcceptanceUI.xcresult` under
  `DerivedData/iPadPolish`. Includes actual synthetic letter-key remapping,
  conflict swap, relaunch persistence, and pause/resume on the new binding.
- iPhone 18 Pro: seven passed initially; large-text help navigation skipped
  a row using full-page swipes. Smaller, direction-aware test drags fixed the
  navigation helper; the focused rerun passed. Results: `PhoneAcceptance`
  and `PhoneLargeText` bundles under `DerivedData/iPadPolish`.
- iPad mini and iPad Pro 13-inch: **2/2 UI tests each**, `MiniAcceptance`
  and `LargePadAcceptance`, covering real portrait/landscape rotation,
  complete scores, and attached-keyboard presentation fixtures.
- Examined screenshots, including narrow stacked headers. All 164,864 room
  pixels form identical 4×4 blocks in 11-inch and mini landscape captures;
  mini portrait uses identical 2×2 blocks. Original 3× prototype also passed.
- Release macOS build and deep code-signature verification passed. Built app
  copied to the root; `~/Desktop/Glider.zip` created (about 17 MB).
- `git diff --check` passed. Selected screenshots: `evidence/2026-09-18/`.

Limits: simulator keyboard-presence fixtures test the presentation paths;
physical Bluetooth/Magic Keyboard attachment/detachment still needs a device
play-test. XCTest's Return synthesis did not reach UIKit in the iOS 27 runner,
so the hardware UI test uses the remapped pause key to verify responder return;
reserved-key rejection and session phase behavior are covered separately.
An explicit Return key command is provided for UIKit/SwiftUI focus handling.
Failed exploratory UI runs spent time collecting simulator diagnostics; those
completed test processes were stopped and acceptance disabled verbose failure
diagnostics. No production engine behavior was changed to accommodate tests.

Separate work appeared during the session: AppStore assets/scripts, a privacy
manifest and its project resource entries, and AppStoreScreenshotTests. These
are preserved and excluded from the iPad feature commit. The manifest is valid
and is present in the shared checkout's build. The original Python asset-tool
edit is also untouched. No public App Store submission is part of this task.

Next action: push the feature, run `Tools/testflight.sh` with a temporary
mode-600 API key obtained from AustinLand (never logged/committed), and verify
the resulting universal 1.4 build in App Store Connect. Rollback is the previous
TestFlight build or rebuilding the preceding commit with a fresh build number.

The final 13-inch iPad screenshots were also checked: every original room pixel
occupies exactly 5×5 physical pixels, in both touch and keyboard layouts
(2560×1610 room, origin 96,283 on the 2752×2064 display). Implementation commit
`687b06e` is pushed to `origin/main`. Archive metadata confirms universal
**1.4 (202609181938)**, iOS 17+, and the bundled concurrent privacy manifest.

Release outcome: `Tools/testflight.sh` uploaded **1.4 (202609181938)** through
AustinLand's App Store Connect key. Apple reported **Upload succeeded** and
**EXPORT SUCCEEDED** at 15:40:49 EDT. The temporary key file was removed by the
release helper after export. App Store Connect then confirmed processing
**VALID** and internal state **IN_BETA_TESTING**; build ID
`f909964a-a90c-459c-95a0-79b1a2a39440`, app `6787770089`. The existing blank
English testing-notes localization was populated with these changes.
External state is `READY_FOR_BETA_SUBMISSION`, matching the prior releases;
this task did not expand the tester audience or submit public App Store review.
The concurrent App Store preparation was independently committed as `425d74e`
and pushed; its privacy manifest is included in this archive. The only remaining
unrelated tracked edit is `Tools/glidertools/__init__.py`. Next action: user
play-testing of 1.4, including real keyboard attach/detach and touch comfort.

## 2026-11-17 — Glider 1.5 quality and Duo release

Updated the main checkout from GitHub to `d1005fe`. Parallel review branches
covered Duo layouts, original gameplay, and house persistence/editor/map
behavior. The integration checkout handled controls, audio, accessibility,
verification and releases. Xcode was updated locally to 27.2 (27B52) with
the iOS 27.1 and both iOS 27.2 simulator variants.

The release revision is `d82016b`, tagged `v1.5`. Verified 135 macOS-hosted
tests, 11 on iPhone 17 Pro, 11 on iPad Pro 11-inch, and 9 each on Duo 27.1
and 27.2. Device Hub host-key testing confirmed persistent bindings, pause,
and input isolation at results. The same flight survived all four Duo poses.
See [the completed checklist](QUALITY.md), [release notes](../releases/1.5.md)
and [captured evidence](../../evidence/2026-11-17/README.md).

Mac: Apple accepted notarization submission
`eb823fd3-b2db-4614-8eee-29a025d9ce20`. Verified both Intel and Apple
silicon architectures, the stapled ticket and Gatekeeper acceptance.
Downloaded the published [GitHub release](https://github.com/amcchord/glider-mac/releases/tag/v1.5)
and matched its SHA-256 to the local signed artifact:
`d7aadea140764b4fd51a82ccb0c38a7494edb7cab68071c739eb8e3cc4f56207`.

Mobile: archived and uploaded 1.5 (202611180015), iOS 17+, device families
1 and 2, to the existing TestFlight app. Prior local archives, the previous
GitHub release, and the pre-existing asset-tool edit were preserved. Rollback:
reinstall the previous Mac release or select the prior available TestFlight
build; if necessary, rebuild the previous revision with a new build number.

Apple confirmed mobile build `5ada940b-bb0d-4afe-81f5-2c55c7e3f1c9` as
`VALID / IN_BETA_TESTING` for the existing internal testers. External state
remains `READY_FOR_BETA_SUBMISSION`. No public submission or tester-group
changes were made. Next action: physical-device playtesting, particularly
thumb reach near the fold.

Verified the en-US TestFlight testing notes after posting. The independent
[GitHub acceptance run](https://github.com/amcchord/glider-mac/actions/runs/44205783531)
passed both test stages (Duo interface and companion iPad keyboard).

## 2026-11-17 — Duo laptop gameplay layout

Integrated `codex/duo-laptop-fullscreen` at `b89cd06`. A horizontal fold
now gives the entire unobstructed upper pane to the room, including both
exits and the floor. The room title, score, inventory and Pause share the
lower pane with the controls. A short lower pane places the instruments
between the thumb columns; keyboard mode hides only the pads. Rendering
and physics at the original game resolution did not change.

The new full-pane and short-window tests failed on 1.5 and passed after
the change. From the integrated checkout, all 136 Mac-hosted tests and
three Duo interface tests (nine-digit score, keyboard layout, and pause /
resume) passed. Verified the [running laptop layout](../../evidence/2026-11-17/duo-laptop-fullscreen.png)
in Device Hub on iOS 27.2. No TestFlight upload or new release; the next
device check is physical Duo play with the lower scoreboard.

## 2026-12-08 — Glider 1.6 full audit, ergonomics, and release

Completed a full-stack quality audit and parallel implementation pass
across the Glider PRO and Glider 4 engines, shared audio/persistence/House
Explorer layers, macOS shell & House Editor, and iPhone/iPad/iPhone Duo
touch ergonomics (`83622ee..f7e29c9`), followed by the version 1.6 bump (`5bc6560`).

Verified on remote `Mac-Studio` (Xcode 27.2 / `27B52`): **206/206** macOS
`GliderTests` passed (including byte-exact bundled house round-trips), **17/17**
active `GliderMobileUITests` passed on both `iPhone 18 Pro` (iOS 27.0) and
`iPad Pro 11-inch (M5)` (iOS 27.0), and `iPhone Duo` cover layout, 2×2 Pause
settings, `iPad mini` portrait scaling, and `iPad Pro` dark launch background
were visually verified across 33 simulator and render captures with 0 compiler
warnings. See [the 1.6 release notes](../releases/1.6.md).

Mac: built universal (`x86_64` + `arm64`) Release `1.6 (20261209015641)`;
Apple accepted notarization submission `55b35e04-9b3b-44b7-afe9-e8ce12d2fb75`.
Verified stapled ticket, `codesign --verify --deep --strict`, and Gatekeeper
acceptance. Artifact `dist/mac-release-zQ0GifGo/Glider.zip` SHA-256:
`29c79f2f828761a94baae33fd21e9ed9045eab5fdfe005e74db06ab2d08b5f1e`.

Mobile: archived and uploaded `1.6 (20261209015751)` to App Store Connect
(`6787770089`). Apple confirmed build `85337b58-77e2-43f0-8df9-9660444c12af`
as `VALID / IN_BETA_TESTING` for internal TestFlight testers (external state
remains `READY_FOR_BETA_SUBMISSION`), and `en-US` testing notes were posted
and verified (`15beaec7-6efb-4fa9-99ea-8981fbbd9c5a`). The pre-existing
unstaged `Tools/glidertools/__init__.py` edit was preserved untouched.

## 2026-12-16 — 1.7 quality pass and release preparation

Started with a fast-forward pull of GitHub main (`0e89514`). The project
already supported Duo. Three agents and the integration owner used separate
`codex/dec-duo`, `codex/dec-engine`, `codex/dec-storage` and
`codex/dec-shell` checkouts. All changes were integrated on main, with
checkpoints pushed through `6497e06a89f8e0ec9b7986eb0f5c3d706f7f9dfc`.
See the [checklist](QUALITY-1.7.md) and [screenshots](../../evidence/2026-12-16/README.md).

- Fixed short and narrow Duo layouts and hinge-safe areas, HUD timing and
  pause gestures. After manual folding, the landscape cover exposed a
  hidden row in Pause. The first fix made the controls tappable but still
  broke labels. `c501dc7` keeps labels readable and `6497e06` also
  restores the house list's leading margin.
- Compared Glider 4 with Pascal `Coordinate`, `GetInput`, `SearchRects`
  and `SetRoomState`. Matched band launch and pickup order, heat lift,
  burning bounds, room state and time bonuses. Included the last star
  in the PRO score. Preserved linked saves, score identities and companion
  files. Verified the old standalone Part 2 save resumes at 41/63.
- Added Mac search, restart protection, editor save points and classic
  object copy/move fidelity. Fixed cancelled map rendering and refitting.
  The downloaded Mac app opened, filtered the picker, disabled Play/Edit/
  Explore on no results and navigated from Monty Hall to Welcome to Part 2!
- Final local acceptance: 239 Mac tests, 17 UI tests each on iPhone 17 Pro
  and iPad 11, 13 on each of the two Duo runtimes. A device Release build
  compiled without signing. Mac key input through Device Hub confirmed
  Move Left changed to J across relaunch; reset to Left/A and rechecked.
  The full acceptance matrix and commands are in the checklist and
  [runbook](../operations/RUNBOOK.md).
- Built universal Mac 1.7 (20261217021238) at `c501dc7`, after replacing a
  private draft candidate. The only later release source change was in
  iOS/MobileRootView.swift. Apple accepted submission
  `88e05ae7-404a-4840-aa9f-f59277ec9c51`. The GitHub draft download matched
  `dist/mac-release-YpQlrXBg/Glider.zip` byte for byte, passed codesign,
  Gatekeeper and stapler checks, and contained x86_64 and arm64. Kept
  previous local builds and v1.6 for rollback. No mobile upload or public
  store changes. User's existing tools edit was left unstaged.

### Publication

Published [v1.7](https://github.com/amcchord/glider-mac/releases/tag/v1.7)
at `6497e06` after [release CI](https://github.com/amcchord/glider-mac/actions/runs/49958215902)
passed 239 Mac, 13 Duo and 4 iPad keyboard tests. Fetched the tag and
re-downloaded the published ZIP. Its SHA-256
`524da4ddde8f672922c451fb476445f600113bef25170c970a268b0ca45753d9`
matched the signed build; signature, notarization, Gatekeeper and universal
architecture checks passed again. Roll back with the retained v1.6 release.

Main also includes the separate workflow-only maintenance commit `674d35e`.
Pinned Node 24 checkout and upload actions, verified both jobs' checkouts
and downloaded the new Mac artifact (239 passes, no warnings). Skipped
redundant rebuilds on documentation-only pushes. Next: physical Duo reach
and haptic checks when hardware is available.

## 2026-12-16 — TestFlight 1.7, Watch and TV

- Compared GliderApp and Tools/testflight.sh at main `562fb3ff908f86854e97da6c1fd15bdf3d5a6b02`
  to v1.7: identical. Uploaded the signed iPhone/iPad archive with
  Tools/testflight.sh. Verified App Store Connect build 20261217023919
  (`a2876f74-d506-4609-a9f6-c0cb91fb667c`) VALID / IN_BETA_TESTING
  and set Duo/iPad test notes. Retained 1.6 (20261209015751) for rollback.
  No external beta review, public submission or changes to the Mac release.
- Integrated codex/watch-tv `479b753` from worktrees/dec-shell on main.
  Added standalone Watch and TV schemes with shared game sessions, Watch
  touch/Crown steering, TV remote and controller input, local checkpoints,
  scoreboards and practice continues. No Watch or TV distribution.
- Xcode 27.3: 242 Mac tests, two 40 mm Watch UI tests and one TV remote
  test passed. Unsigned iOS, tvOS and watchOS Release device builds passed.
  [Simulator evidence](../../evidence/2026-12-16/README.md#watch-and-tv-follow-up).
  Next check physical device input and audio. Preserved the local tools edit.

### Watch and TV TestFlight uploads

- Integrated `codex/console-testflight` from worktrees/dec-shell.
  The Glider-iOS archive at `d799be169d64f05dc954a9b15b84246349b8692d`
  includes GliderWatch.app (1.7, 20261217031257), companion ID
  com.mcchord.glider, independent execution enabled. Checked nested
  signatures, IDs, version and build numbers before upload.
- Xcode had no registered tvOS development device. Deferred signing to
  App Store Connect export (`4afb172`). Apple rejected the initial TV
  catalog because Xcode added and doubled SVG renditions. Preserved all
  sources in Tools/TVArtwork and checked the exact pixels of all 13
  compiled renditions. Glider-TV 1.7 (20261217031556) at
  `a6a1e8990ae179c29de60d0acb268b2e7d3c6dd6` uploaded successfully.
- Xcode 27.3: both Watch tests (Crown and touch), the TV remote test
  and the Duo rotation/scoreboard test passed in the integration checkout.
  Retained iOS 20261217023919 as rollback. No new testers, public store
  submission, or external beta review.
- Apple marked build `28f352ef-0e52-4bea-ac81-73035df2ee6f` VALID /
  IN_BETA_TESTING. Added en-US testing notes. Apple's file-size report
  includes nonzero downloads for 52 distinct Watch model identifiers
  under the parent iOS bundle.
- TV build `85910998-29c3-422e-b0ad-c409e1ee93c0` is also VALID /
  IN_BETA_TESTING. Added remote and gamepad test notes. Next: hardware
  play-testing on both platforms.

## 2026-12-17 — Web player, editor and McChord.net

- Integrated `codex/web` into `main` from `b48cb03` by fast-forward to
  `c420775455c96b4191a5c9c6f7bbf09c3c19e95a`. Web/ compiles the Swift
  engine and Mac editor model to WASI. Added browser controls, audio,
  local imports, saves, scores and house editing. Original native
  release and TestFlight unchanged.
- Integration checkout: Swift 6.4.4 browser build and Web/check.mjs
  passed, including all 22 PRO file round trips and linked G4 resume.
  Xcode 27.3: 242/242 Mac tests passed (DerivedData/WebMac.xcresult).
  Chromium desktop and WebKit phone/tablet: 19 passed locally and
  19 passed on production. The exhaustive startup sweep is desktop only
  (two intentional mobile skips). Tested file drops, linked G4 imports,
  local-only data, checkpoints, switch links, object movement, room
  creation, playtests, download and reopening.
- Authorized first deployment at https://mcchord.net/glider/. Preflight:
  404, no existing path to back up. Staged outside docroot, verified
  SHA-256 on all 41 files before and after no-clobber rename. Route
  redirects to the trailing slash and returns 200. 32 houses / 4,756
  rooms. Downloaded source archive SHA-256:
  `642f06f8dcc6a25524d811dffe718de7610ca327eebf9dbb4b4efd6004328642`.
  Rollback: move this release out of the web root to restore the absent
  path. No other site or server configuration changes.
- Next: physical touch, mobile audio and file-download checks. No
  physical hardware testing or native store uploads in this pass.

## 2026-12-17 — Apple TV display, menus and TestFlight

- Fast-forwarded `codex/tv-polish` from the dec-shell worktree into
  `main` at `7710a12a8592a7628d01852cc8d8e3b4850c2205` (base `44af0ae`).
  Console: full-height room with a separate score panel, optional
  stretched full screen, preview library, quick play, Continue and
  remote-focused menus. GameSession: update stars and allow explicit
  Play even with no opening message. No game physics changes.
- Integration checkout, Xcode 27.3: Release tvOS device build passed.
  All seven remote UI tests passed at both 1080p and 4K, including
  both room layouts, controls, focus, practice, completion and Continue.
  Mac 242/242 and Watch 2/2 passed. See
  [simulator captures](../../evidence/2026-12-17/README.md).
- Confirmed tvOS 1.7 build 20261217031556 was in internal testing and
  left it available for rollback. Authorized tvOS-only TestFlight upload
  via `GLIDER_SIGN_ON_EXPORT=1 Tools/testflight.sh tvOS`. Archive and
  automatic distribution export succeeded. Checked bundle ID
  `com.mcchord.glider`, TV icon layers and Top Shelf dimensions.
- Apple confirmed tvOS 1.7 (20261218001159), build
  `97dfe7a9-5c5f-4163-a0bb-a776fb0039e6`, VALID / IN_BETA_TESTING.
  Verified en-US testing notes by readback. No tester changes, external
  review, public store release, web deployment or other platform uploads.
  Left the unrelated local tools edit untouched.
- Next: on actual Apple TV hardware, check all four room edges, remote
  and gamepad release, audio, saving and Continue. Hardware was not
  available for this pass.

## 2026-12-17 — Glider 4 web player audit

- Fast-forwarded `codex/web-classic` from worktrees/dec-shell into main
  (base `9f4c946`, changes `974a4a1`, final spacing `212fc1970372be812e8834d8342368da9e7edd22`).
  Updated the library, links, game HUD, dialogs, audio mixer, loading,
  packaging and Web/tests. [Findings and captures](WEB-QUALITY.md).
- Built in the integration checkout with the cached Swift 6.4.4 compiler
  and WASI SDK under worktrees/dec-shell/DerivedData/WebSDK. Preserved
  the previous local build as DerivedData/Web/site-c420775. The final
  42-file static site is under DerivedData/Web/site. source.zip passed
  integrity checks; SHA-256
  `e0a823fa3cc6f545bd2ff6c717973c48eb255b2399200d60256d714c480bc7e7`.
- Node bridge checks passed. Playwright 37 passed, two intentional
  skips on mobile; rechecked after final CSS changes. No native source
  changes or native test runs. Left unrelated local tool changes alone.
  No production deployment, release or TestFlight action. Next: request
  permission to update the public site and test on physical devices.

## 2026-12-17 — Publish web player 212fc19

- With approval, published main's tested Web build
  `212fc1970372be812e8834d8342368da9e7edd22` at https://mcchord.net/glider/.
  Confirmed all 41 live files matched c420775. Verified all 42 staged
  checksums and used same-volume, no-clobber renames. Only the Glider
  directory changed. All live and backup files matched their manifests.
- Rollback: verify the live release, move it aside and restore the
  previous tree from `/tmp/glider-c420775-backup.cpNdlxCO/glider`
  using the runbook. The local snapshot also remains in
  DerivedData/Web/site-c420775.
- Site root 200; /glider 301 then 200. Verified the public source.zip
  digest against the build above, 32 houses, 4,756 rooms, default
  The House and Slumberland links. Public Playwright: 37 passed, two
  intentional skips. Next: align the presentation to the supplied
  title-screen reference.

## 2026-12-17 — Glider 4 color title and web publication

- Merged codex/web-title (worktrees/dec-shell) into main by fast-forward,
  `2da5164bb1035fe4686d855e39f6ad043a0cb9a5`. Added the decoded
  Glider 4 title and folding guides, idle planes, tips and a separate
  house chooser. Updated Web controls, dialogs, editor theme and tests.
  See [screens and findings](WEB-QUALITY.md). No engine or native changes.
- Repacked in the main checkout with the existing WebAssembly build.
  The bridge and source archive checks passed. source.zip SHA-256:
  `555c3ad777196578d25e3833ea8f9dcbb67b929b36c4ffb2070e918fa004447d`.
- Published the corrected web player to https://mcchord.net/glider/.
  Verified the prior 42 files, staged and verified 45 new files, then
  used same-volume no-clobber renames. Both trees matched their expected
  hashes after the update. For rollback follow the runbook and restore
  `/tmp/glider-212fc19-backup.5UdqKOLW/glider`. The local copy
  remains in DerivedData/Web/site-212fc19.
- Site root 200, /glider 301 then 200; the public HTML and source
  archive matched locally. 32 houses, 4,756 rooms. Playwright on local
  and public builds: 40 passed each, two deliberate mobile skips each.
  Next: check multitouch, sound interruptions and downloads on hardware.

## 2026-12-18 — Web saved-game title fit

- Fast-forwarded codex/web-title-fit (worktrees/dec-shell) into main
  at `512b70080dbdac3066ea6a53070591828c3199a9`. At 1834 × 552 the
  viewport-sized buttons left 29 px for The House, wrapping it onto
  eight lines. Web/style.css now sizes the row against the title art
  and places the controls beside it in wide, short windows.
  [WebKit capture](../../evidence/2026-12-18/web-saved-title.png).
- The new Web/tests/site.spec.js reload and resize test failed on all
  three projects before the fix and passed after it. Checked 272 viewport
  sizes per engine in Chromium and WebKit. The full local rerun after
  interruption passed 43 tests with two deliberate mobile skips. The
  bridge checks and source archive integrity passed. No native changes.
- Repacked DerivedData/Web/site and preserved site-2da5164. No production
  changes. Next: confirm publication, then run the web deployment checks.

## 2026-12-18 — Publish the saved-game title fix

- With approval, pushed main through `5e19ae4` to GitHub and published
  the tested build of `512b70080dbdac3066ea6a53070591828c3199a9`
  to https://mcchord.net/glider/. The live 2da5164 tree and staged
  512b700 tree each matched all 45 local SHA-256 checksums. Verified
  both again after switching directories on the same volume.
- For rollback, verify and move the current tree aside per the runbook,
  then restore `/tmp/glider-2da5164-backup.oaFl9ACU/glider`. The prior
  local build remains in DerivedData/Web/site-2da5164.
- Site root 200; /glider 301 then 200. The public HTML, CSS and source
  archive matched the build (source.zip SHA-256
  `e87523962e279e93c2c11ee619e56f00e289b66536e875769432f94802b1295f`).
  Catalog: 32 houses, 4,756 rooms. Public Playwright: 43 passed, two
  deliberate mobile skips. The live 1834 × 552 WebKit screenshot matched
  the local capture byte for byte. Continue resumed the saved room.
  Next: check multitouch, sound interruptions and downloads on hardware.

## 2026-12-18 — Web flight bar

- Merged `codex/web-flight-bar` at `60a9761` into local main. Web now
  shows the picker room number on ruled paper, the room name, a centered
  score and labeled supply sprites. Narrow screens keep the counts and
  a 44 px Pause target. The bridge holds the outgoing room number until
  the Glider 4 time bonus ends, without changing checkpoint data.
- Rebuilt WebAssembly and the 45-file site. `node Web/check.mjs` passed
  round trips, undo/redo, resume and the first Glider 4 room transition.
  Playwright: 46 passed, two mobile skips. Checked long names, a nine-digit
  score and all PRO supplies at widths from 320 to 1568 px. Reviewed WebKit
  captures from a test save of The House, room 5, at 1568 × 952, 390 × 844
  and 844 × 390. No hardware tests; only the web player changed.
- Verified source.zip integrity and SHA-256
  `85662896ece938650cc90ff73ad626ad8dc5e9a0dfdf51d1ffa5414f6942900e`.
  Kept the last live build locally at `DerivedData/Web/site-512b700`.
  No push or production change. Next: confirm publication.

## 2026-12-18 — Publish the web flight bar

- With approval, pushed main through `0df297b` to GitHub and published
  the tested site from `60a9761cff0a0111473a8c7c4c1f64309d1e2024`
  at https://mcchord.net/glider/. Compared all 45 SHA-256 checksums for
  each release before and after the same-volume directory switch.
- To roll back, verify and move the live directory aside per the runbook,
  then restore `/tmp/glider-512b700-backup.OpCsdhFn/glider`. The previous
  build is also in DerivedData/Web/site-512b700.
- Root 200; /glider 301 then 200. Public HTML, CSS, JS, engine, catalog
  and source.zip matched local checksums. Verified 32 houses, 4,756 rooms.
  Public Playwright: 46 passed, two intentional mobile skips. Room 5
  WebKit screenshots matched all three local captures byte for byte.
  Next: check touch input and sound interruptions on hardware.

## 2026-12-18 — Web house builder

- Integrated `codex/web-house-builder` into local main: `fd20764` for the
  editor, `32f1617` for the downloadable source. The editor has a room
  strip, searchable floor plan, zoom and overview, rendered palette,
  drag-and-drop placement and draggable start. The web starter opens
  right with optional vents. Adding a neighboring room can open both
  adjoining walls in one undo step. Existing houses and Mac defaults
  are unchanged.
- Built the WASM site and ran `node Web/check.mjs`, including flight to
  the second room without losing a life, undo/redo, byte-exact export,
  non-mutating previews and classic room transitions. Mac: 242/242 passed
  (DerivedData/HouseBuilder-fd20764.xcresult). Final local Playwright:
  52 passed, two intentional mobile skips. Reviewed WebKit desktop and
  phone screenshots of the new builder and Slumberland's 383-room map.
- Checked all 14 changed source files against source.zip and verified
  ZIP integrity. SHA-256:
  `8bb49f5eb96ec0f808da80d9cd1347d210107c64f3f2535bb9e2d700fc983e5b`.
  Kept the live build in DerivedData/Web/site-60a9761. No builder push
  or deployment. Next: confirm publication.

## 2026-12-18 — Published web house builder

- Pushed the editor (`fd20764`), source packaging (`32f1617`) and test
  evidence (`1d866de`) to GitHub main. Published the tested build from
  `32f16177fa56d74cc06503cdd60b2e7add39a1a9` at https://mcchord.net/glider/.
- Verified all 45 SHA-256 checksums for each release before and after
  the same-volume directory switch. To roll back, verify and move the
  live directory aside per the runbook, then rename
  `/tmp/glider-60a9761-backup.qPepyez1/glider` into place. Local copy:
  `DerivedData/Web/site-60a9761`.
- Root 200; /glider 301 then 200. Public HTML, CSS, JS, engine, art
  archives, catalog (32 houses, 4,756 rooms) and source.zip matched the
  tested build. Source ZIP SHA-256:
  `8bb49f5eb96ec0f808da80d9cd1347d210107c64f3f2535bb9e2d700fc983e5b`.
- Public Playwright: 52 passed, two intentional mobile skips. Built a
  three-room house. With the in-game clocks set to the same time, WebKit
  captures of the builder at 1280×800 and 390×844 and the Slumberland
  map at 1280×800 matched the local images byte for byte.
  Next: check touch placement and dragging on physical devices.

## 2026-12-18 — Web touch controls and linked Glider 4 authoring

- Local main `af95f0a` in Glider. Added the format choice, linked Pascal
  writer and classic tools in Web/Bridge and Web/src. The editor keeps
  the board visible, supports tap placement and direct drags, previews
  the landing point with magnification and offers one-pixel movement.
- Checked the original RoomEditor_103 Pascal defaults and The House's
  40 + 23 files. Built with Web/build.sh and the Swift/WASI kit from
  worktrees/dec-shell/DerivedData/WebSDK. Web/check.mjs passed: 36 classic
  tools, linked ZIP reimport, byte comparison, flight from room 40 to 41,
  room 63 exit, undo, link renumbering and the object limit. All 14 changed
  Web files matched source.zip. No native engine or Xcode project changes.
- Local Playwright: 58 passed, two intentional mobile skips. Checked
  cancellation, live positions and narrow layouts. A temporary WKWebView
  test host in DerivedData/WebTouchQA drove palette and room drags then
  tapped the object, both formats and orientations. iPhone 17 Pro 4/4
  (phone4.xcresult); iPad 11 4/4 (pad3.xcresult). Simulators only.
- No GitHub push or production change. Next: confirm publication, then
  check finger placement on physical devices.

## 2026-12-18 — Published touch placement and linked Glider 4 authoring

- Pushed main through `3e4e1f5` (documentation and captures) and published
  the tested static build from `af95f0a70f2773e4ac444598cdef796288755d7c`
  to https://mcchord.net/glider/. Web/check.mjs passed. Confirmed the
  engine matched the tested WASM and all 14 changed web files matched
  the source archive. Source ZIP SHA-256:
  `efffef2c212fc9df7642f8e811ddded9c6220c5ad8ab55d9b4b0a4ded63d0c04`.
- Checked 45 SHA-256 hashes for each release before and after the
  same-volume switch. For rollback, verify and move the live directory
  aside per the runbook, then rename
  `/tmp/glider-32f1617-backup.FOoy8B4m/glider` into place. Verified local
  copy: `DerivedData/Web/site-32f1617`.
- Root 200; /glider 301 then 200. All 45 public files matched the
  tested build byte for byte. Catalog: 32 houses, 4,756 rooms.
  Public Playwright: 58 passed, two intentional mobile skips. Separately
  created 63 rooms in a 390×844 WebKit session, downloaded a ZIP of two
  13,830-byte files (40 + 23 rooms) and reopened all 63 rooms.
  Next: test on physical phones and tablets.

## 2026-12-18 — Browser controls, global boards and public handbook

- Main `5590ffa`: added keyboard bindings, the public GitHub and original
  source links, landscape instruments, a compact Pause menu and optional
  per-house global boards. Browser scores stay separate. No new production
  changes; `af95f0a` remains live. Next: confirm database provisioning and
  web publication. Keep the SQLite file out of the release directory.
- Local PHP lint, Web/check.mjs and Web/check-scores.mjs passed. Checked
  rank 25, ties, invalid and expired tickets, an exponent-like random ID,
  duplicate posts, game-over name entry, practice and a second browser.
  Playwright: 66 passed, three device-specific skips against loopback.
  With simulated 62px side insets and 21px bottom inset, WebKit gave the
  room 505.66 × 318 CSS pixels, up from about 416 × 262. No physical
  Safari test. All 11 changed Web files match source.zip (SHA-256
  `f586e93f58e2b40073a1b13dfafa0560766c54dc6e38e09535c436f1c2c87975`).
- Confirmed the repository is public. Added a short README, two 15 fps
  recordings of the WebAssembly game, player and development guides, and
  platform screenshots. The Mac Slumberland render test passed. Reused
  simulator captures and captured WebKit locally. Verified 99 local links
  and media references. No native changes or TestFlight submission.

## 2026-12-18 — Published the web player and shared scores

- Published `5590ffa879338ef77aa94ba69f4bdd41e92d319d` from main
  (identical Web tree at `b39724f`) to https://mcchord.net/glider/.
  Rechecked PHP syntax, isolated score integration, Web/check.mjs,
  source ZIP and the contents of all 32 house archives before staging.
- Verified existing PHP-FPM and PDO SQLite. Created the private score
  directory and database as in the runbook (700/600, www-data).
  SQLite quick checks passed. No configuration or service changes.
- Verified all 45 previous and 46 new SHA-256 hashes before and after
  the swap. For rollback, follow the runbook and restore
  `/tmp/glider-af95f0a-backup.L0Dl5PXI/glider` (af95f0a).
  Keep the database intact. Local fallback: `DerivedData/Web/site-af95f0a`.
- Root 200, /glider 301 then 200. All 45 static HTTP hashes matched,
  including source.zip. All 32 score endpoints returned uncached JSON.
  Public browser tests: 66 passed, three intentional skips. Mobile
  WebKit also confirmed a full-height room, start ticket, qualifying
  name prompt and Skip. No synthetic score posted to production.
  Next: check landscape controls and editor on physical devices.

## 2026-12-18 — Glider link previews

- Published `660bc14cf7b7074b727afc2374e319e1ee5445ee` from main to
  https://mcchord.net/glider/. The static page now includes Open Graph
  and large-image card tags, a 1200 × 630 TV shelf export and an icon.
  The player, house data, score endpoint and database are unchanged.
- Checked all 46 previous and 48 new release hashes on the host. Restore
  `/tmp/glider-5590ffa-backup.hwEaHaAi/glider`
  (`5590ffa`) per the runbook for rollback. Local copy:
  `DerivedData/Web/site-5590ffa`. All 47 HTTP asset hashes matched,
  the redirect and site root passed, and 32 boards returned JSON.
- Nine focused local tests and the isolated score checks passed.
  A Slack-style range request received the preview in the first 2 KB.
  Apple's Link Presentation framework fetched the image and icon and
  [rendered the live URL](../../evidence/2026-12-18/web-link-preview.png).
  No messages were sent. Public Playwright: 69 passed, three intentional
  skips. Next: check a fresh share after preview caches refresh.

## 2026-12-18 — House link previews

- Published `c56a684fef43ff6454d7a85f1d98ffc64a1651b0` from main to
  https://mcchord.net/glider/. The PHP index selects a packed page for
  each of 32 houses, including aliases. The general card is unchanged.
  The screenshot is the authored entrance, lit for three dark starts.
- Confirmed PHP-FPM and same-device staging. Checked all 48 live files
  before swapping and all 112 new files before and after. Roll back per
  the runbook using `/tmp/glider-660bc14-backup.dzOTubfu/glider`
  (`660bc14`, verified; local copy `DerivedData/Web/site-660bc14`).
  No service, database or game changes. Redirect and site root passed.
  Verified 110 public hashes, source contents, and 32 read-only boards.
- PHP lint, engine/editor checks, isolated score tests, nine focused
  local browser tests and the local and public preview checks passed.
  Slack-style request: title and image in the first 2 KB. Apple rendered
  [The House](../../evidence/2026-12-18/web-link-the-house.png) and
  [Slumberland](../../evidence/2026-12-18/web-link-slumberland.png).
  No messages sent. Public Playwright: 69 passed, three intentional skips.
  Web only; no native rebuild. Next: share a fresh link from Houses.

## 2026-12-18 — Mobile Safari pad holds

- Reproduced [text selection](../../evidence/2026-12-18/web-safari-selection.png)
  in iOS 26.5 Simulator Safari on iPhone 17 Pro. The old build failed
  long presses on the arrow, Energy and Fire. Verified the fix with
  XCUITest in portrait and landscape locally, then landscape on the
  live site: [held](../../evidence/2026-12-18/web-safari-hold.png) and
  [released](../../evidence/2026-12-18/web-safari-release.png). Dragging
  into the room did not pause. The Pause button still worked.
- Published `5652a09d8985f5216931bf71d25e28329fc310e8` on main to
  https://mcchord.net/glider/. Verified PHP-FPM, same-device staging,
  all 112 files before and after the swap, 110 public asset hashes and
  both revisioned URLs. Roll back per the runbook from
  `/tmp/glider-c56a684-backup.iLcgRixE/glider` (`c56a684`;
  local copy `DerivedData/Web/site-c56a684`). No server configuration,
  database or native app changes.
- PHP lint, engine/editor checks, isolated score checks and focused
  browser tests (20 passed, one skipped) passed. All 32 previews,
  boards, redirects, site root and source archive verified.
  Public Playwright: 75 passed, three intentional skips. Next: check
  two-thumb steering and interruptions on physical iPhone and iPad.
