# Glider — December 18, 2026

## Live web release

The repo is public. See the [handbook](../README.md), [platform
screenshots](../guide/platforms.md) and [controls](../guide/play.md).
The browser now supports landscape side instruments, keyboard mapping,
credits and an opt-in top 25 per hosted house. PHP and SQLite are live.
Keep the database outside the release tree on future updates.

[Web player and editor](https://mcchord.net/glider/) deployed from
`5652a09`. Holding a pad in Safari no longer selects text.
Verified [hold](../../evidence/2026-12-18/web-safari-hold.png) and
[release](../../evidence/2026-12-18/web-safari-release.png) in the
iPhone 17 Pro simulator. All 32 house links show the name and opening room
([example](../../evidence/2026-12-18/web-link-the-house.png)); the
[general card](../../evidence/2026-12-18/web-link-preview.png) is unchanged.
Local files, drafts and checkpoints stay
in the current browser. See [build](../../Web/README.md) and
[operations](../operations/RUNBOOK.md#web-deployment).

Choose Houses → New house for [Glider 4 or Glider PRO](../../evidence/2026-12-18/web-house-format.png).
Glider 4 links files after every 40 rooms. The
[phone magnifier](../../evidence/2026-12-18/web-touch-place.png) and
[tablet palette](../../evidence/2026-12-18/web-builder-tablet.png) are live.
All 32 public boards responded. Verified a qualifying flight and Skip
in mobile WebKit without posting a score. See the [journal](JOURNAL.md)
for verification and rollback. Next: check the landscape controls and
editor on physical iPhone and iPad hardware.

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
