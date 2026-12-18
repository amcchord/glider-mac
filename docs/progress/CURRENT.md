# Glider — December 18, 2026

[Web player and editor](https://mcchord.net/glider/) deployed from
`32f1617`. 32 hosted houses; local files, drafts and checkpoints stay
in the current browser. See [build](../../Web/README.md) and
[operations](../operations/RUNBOOK.md#web-deployment).

Choose Houses → New house to open the [builder](../../evidence/2026-12-18/web-builder.png).
The [room map](../../evidence/2026-12-18/web-builder-map.png) and
[flight bar](../../evidence/2026-12-18/web-flight-bar.png) are live.
52 browser tests passed on the public site; the all-house sweep runs
only on desktop (two mobile skips). 242 Mac tests passed locally.
See the [journal](JOURNAL.md) for verification and rollback.

Local main `af95f0a` adds Glider 4 creation and touch placement. The
[phone magnifier](../../evidence/2026-12-18/web-touch-place.png) and
[tablet palette](../../evidence/2026-12-18/web-builder-tablet.png) are
in the local web build only. 58 browser tests passed (two mobile skips).
Eight drag tests passed on iPhone and iPad simulators. No hardware run.
Next: confirm GitHub push and site publication.

## Native 1.7

[GitHub v1.7](https://github.com/amcchord/glider-mac/releases/tag/v1.7) is
published at `6497e06a89f8e0ec9b7986eb0f5c3d706f7f9dfc`. The signed,
notarized Mac ZIP was verified after download. The [quality pass](QUALITY-1.7.md)
and [release CI](https://github.com/amcchord/glider-mac/actions/runs/49958215902)
passed.

Internal [TestFlight](https://appstoreconnect.apple.com/apps/6787770089/testflight/ios)
1.7 is VALID / IN_BETA_TESTING for iPhone, Duo, iPad and Apple Watch
(20261217031257) and Apple TV (20261218001159). Earlier iOS 20261217023919
and tvOS 20261217031556 remain available. Use the paired phone's
TestFlight app details to install on Watch, and TestFlight on Apple TV
for tvOS.

Apple TV now has a full-height room with a right-hand score panel,
optional Full screen, house previews and quick play. See the
[HD and 4K captures](../../evidence/2026-12-17/README.md).
Next: test both modes on a physical TV for edge visibility, remote and
gamepad release, audio, Save and exit, and Continue.
