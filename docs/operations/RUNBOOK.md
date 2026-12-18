# Glider validation and GitHub releases

Run from the project root. Use a fresh result bundle path each time. Keep
each agent's checkout separate, merge reviewed commits into main and record
the tested commit. Don't include unrelated changes. See also [AGENTS.md](../../AGENTS.md).

## Apple Watch and Apple TV

Regenerate the project before building. Use the UDIDs of dedicated available
Watch and TV simulators from `xcrun simctl list devices available`. These UI
tests write local checkpoints for The House. Run from the control checkout:

```sh
xcodegen generate --spec GliderApp/project.yml
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider-Watch \
  -destination "platform=watchOS Simulator,id=$QA_WATCH" -parallel-testing-enabled NO \
  -derivedDataPath DerivedData/Watch test
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider-TV \
  -destination "platform=tvOS Simulator,id=$QA_TV" -parallel-testing-enabled NO \
  -derivedDataPath DerivedData/TV test
```

The independently playable Watch app is embedded in Glider-iOS. Use the
Watch and TV schemes to Run locally. In TestFlight verify control release,
audio routing, suspend and Continue on hardware before wider distribution.
TV checkpoints use purgeable local caches.

For Apple TV display changes run the Glider-TV scheme twice, on dedicated
1080p and 4K simulators. Use separate derived data and result paths.
Example from the December 17 release (`QA_TV` = 4K simulator UDID):

```sh
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider-TV \
  -destination "platform=tvOS Simulator,id=$QA_TV" -parallel-testing-enabled NO \
  -derivedDataPath DerivedData/TVPolish4K -resultBundlePath DerivedData/TVFinal4K.xcresult test
xcrun xcresulttool get test-results summary --path DerivedData/TVFinal4K.xcresult
xcrun xcresulttool export attachments --path DerivedData/TVFinal4K.xcresult \
  --output-path DerivedData/TVFinal4K-frames
```

Inspect Original and Full-screen: both should show all four room edges.
Original has a right-hand score panel; Full-screen shows no overlay. Back
must show the score. The debug status fixture uses nine score digits. The
result fixtures use synthetic win/loss events and can post scores on the QA
simulator. Check Library-PRO, Library-Classic, the last picker row, Controls,
Pause, Options, Scores and game over for clipping and focused actions.

### Internal TestFlight (requires explicit approval)

Run from the integration checkout, one archive at a time. Both targets use
the existing Glider PRO Retro record. Do not upload the Watch scheme by itself.

```sh
Tools/testflight.sh iOS
GLIDER_SIGN_ON_EXPORT=1 Tools/testflight.sh tvOS
```

The iOS archive checks the nested Watch bundle, companion ID and matching
versions. For TV the team has no registered development device: defer
signing to the automatic App Store Connect export. The local archive in
that mode is unsigned and must not be installed or distributed directly.
Check for a successful export, then verify the exact build numbers, platform,
bundle IDs, processing state VALID and internal state IN_BETA_TESTING.
Keep previous builds available. If testing reveals a regression, reinstall
the earlier build for that platform from TestFlight and ship a corrected
build with a new number. Do not expire builds or add external testers
without approval.

An accepted upload may not appear in `/v1/builds` yet. To check the
upload, match the exact build number and platform instead of assuming
the first entry is the newest. This query is read-only:

```sh
GLIDER_ASC_RELEASE_KEY=1 Tools/.venv/bin/python Tools/app_store_connect.py \
  /v1/apps/6787770089/buildUploads --params '{"limit":4,"sort":"-uploadedDate"}' |
  jq '.data[].attributes | {cfBundleVersion,platform,uploadedDate,state}'
```

App Store Connect may show only the parent in `buildBundles`. Verify
Watch delivery by querying `/v1/buildBundles/{id}/buildBundleFileSizes`
for that iOS build with limit 200 and checking for Watch models with
positive download and install sizes. In TestFlight, install the iOS
update first, then use the Watch button in the app details on the phone.

TV icon and Top Shelf sources are in `Tools/TVArtwork`. Keep the
compiled PNGs in `Resources/Assets-TV.xcassets` under GliderApp. Use
`rsvg-convert` at native resolution (for example, PlaneSmall2.svg supplies
Small2.png in the Plane layer). Direct SVG input to Xcode can generate
unwanted 2× renditions. Verify `xcrun assetutil --info` on the archive's
Assets.car: Large layers 1280×768 at 1× only, Small 400×240 and 800×480,
Shelf 1920×720 and 3840×1440, Wide 2320×720 and 4640×1440.

## Acceptance

```sh
git status --short --branch
git rev-parse HEAD
git diff --check
xcodebuild -version
xcodegen generate --spec GliderApp/project.yml
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider \
  -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO \
  -derivedDataPath DerivedData/DecMac -resultBundlePath DerivedData/DecMacRelease.xcresult test
xcrun xcresulttool get test-results summary --path DerivedData/DecMacRelease.xcresult
xcrun simctl list devices available
```

Use QA simulators only. Set `QA_DEVICE` to the selected UDID and
`QA_RUN` to a unique, simple run name:

```sh
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider-iOS \
  -destination "platform=iOS Simulator,id=$QA_DEVICE" -parallel-testing-enabled NO \
  -derivedDataPath "DerivedData/$QA_RUN" -resultBundlePath "DerivedData/$QA_RUN.xcresult" \
  -skip-testing:GliderMobileUITests/AppStoreScreenshotTests test
```

On Duo, insert the two additional skips from the CI workflow for
`HardwareTypingTests` and `testKeyboardRemappingPersistsAndRestoresGameplayFocus`.
Run them on iPhone and iPad. XCTest's synthetic key events do not reliably
reach text fields on these Duo simulators. The store capture is opt-in, not
an acceptance check. To verify the device configuration without uploading:

```sh
xcodebuild -quiet -project GliderApp/Glider.xcodeproj -scheme Glider-iOS \
  -destination 'generic/platform=iOS' -configuration Release \
  -derivedDataPath DerivedData/DecDevice CODE_SIGNING_ALLOWED=NO build
```

## Fold checks

Open the QA Duo in Device Hub. Use the hinge slider and rotation control.
Check the actual active display: the sidebar icon can still indicate closed
when the app has moved to the inside panel. A black screenshot may be the
inactive display. Use `primary` for cover and `primary-1` for inner.

```sh
xcrun simctl launch --terminate-running-process "$QA_DEVICE" com.mcchord.glider \
  -autostartHouse 'The House' -autoplay 1 -autoStatusPreview 1 -autoKeyboardAttached 0
xcrun simctl io "$QA_DEVICE" screenshot --display=primary-1 --mask=black DerivedData/inside.png
```

Compare with [the 1.7 captures](../../evidence/2026-12-16/README.md).
Repeat with `-autoKeyboardAttached 1`. Return to the cover in landscape
and open Pause. Check both lower settings, not just Resume. A rotation
request from a UI test alone does not guarantee the active screen rotated.

## Release gates

With approval for GitHub releases, push main and check the CI run for the
exact SHA. Keep the previous tag and its binaries. Use the project signing
setup; never copy credentials into the repo. The following command notarizes
with Apple and uses a new directory without replacing working copies:

```sh
GLIDER_INSTALL_LOCAL_COPY=0 Tools/notarize.sh
```

Record the returned directory, build number, submission ID and SHA-256.
Check the staged GitHub ZIP against the original with `cmp`. Expand the
download with `ditto -x -k` into a new directory. Run these checks there:

```sh
shasum -a 256 Glider.zip
codesign --verify --deep --strict --verbose=2 Glider.app
xcrun stapler validate Glider.app
spctl --assess --type execute --verbose=2 Glider.app
lipo -archs Glider.app/Contents/MacOS/Glider
plutil -extract CFBundleShortVersionString raw Glider.app/Contents/Info.plist
plutil -extract CFBundleVersion raw Glider.app/Contents/Info.plist
```

Publish only after confirming the draft SHA, asset digest and acceptance
results. Check the published URL, tag SHA and downloaded bytes. Do not
upload to TestFlight or submit to the App Store without separate approval.

If a check fails before publication, leave the draft unpublished. After
publication, use the previous signed release for rollback. Back up user
saves before downgrading. Do not rewrite tags or reset shared history;
ship a corrected version from a reviewed commit.

## Web deployment

Release `5590ffa` added the PHP score endpoint. Keep the existing private
database across deployments. No server restart, Apache change or server-side build. Only
deploy with authorization. See [Web](../../Web/README.md)
for toolchain, build, local server and tests. Use a clean output directory.
Run the Mac tests as well for shared Swift changes.

### Shared scores (requires explicit database approval)

Read [the score guide](../development/scores.md). Before deployment, run
`php -l Web/scores.php` and `node Web/check-scores.mjs` locally. Confirm
the target serves PHP via its existing handler, uses PDO SQLite, and
identify the PHP pool user. Stop if this requires a service change. Never
put the database or a backup under the web root.

First installation only: verify that `/var/lib/mcchord-glider` does not
exist (including as a dangling link), the approved pool runs as www-data,
and the verified staging directory is accessible to it. Substitute the
exact staged path for STAGE. After checking its manifest, the staging
directory needs mode 755 for www-data to read the script. These steps
were completed on 2026-12-18. Skip them on routine deployments.

```sh
install -d -m 0700 -o www-data -g www-data /var/lib/mcchord-glider
runuser -u www-data -- php STAGE/scores.php init
stat -c '%a %U %G' /var/lib/mcchord-glider/scores.sqlite
```

Expect 600 and the PHP user. For subsequent updates, preserve the
database and signing secret. Use SQLite online backup to a new private
path before any authorized schema migration. Do not reinitialize or
delete data on web rollback.

### Stage and verify

Preflight (the existing SSH alias must have a known host key):

```sh
curl -fsSIL https://mcchord.net/glider
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes mcchord.net 'stat -c "%n %F %a %d" /tmp /var/www/mcchord.net /var/www/mcchord.net/glider'
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes mcchord.net 'mktemp -d /tmp/glider-RELEASE.XXXXXXXX'
```

Use an actual short commit for RELEASE and the exact returned path for
STAGE below. Confirm the staging and target devices match. Run from
`DerivedData/Web/site`, confirming the houses match houses.json. Include
only the files below. Compare each staged SHA-256 with the local output
using the remote `sha256sum` with the same files under STAGE.

```sh
shasum -a 256 index.php style.css app.js art.zip classic.zip engine.gz houses.json 128.png 129.png 140.png 141.png 210.png glider-share.png glider-icon.png source.zip scores.php houses/*.zip previews/*.html previews/*.png
rsync -rtR --chmod=D755,F644 -e 'ssh -o BatchMode=yes -o StrictHostKeyChecking=yes' index.php style.css app.js art.zip classic.zip engine.gz houses.json 128.png 129.png 140.png 141.png 210.png glider-share.png glider-icon.png source.zip scores.php houses/*.zip previews/*.html previews/*.png mcchord.net:STAGE/
```

The title screen uses the sprite sheet and mask (128.png and 129.png),
folding guides (140.png and 141.png) and center art (210.png). Expect
112 files for 32 catalog entries. Deploy `index.php` and both preview
files per house. Do not deploy the static fallback `index.html`: Apache
would serve it before PHP and all shared houses would have the same card.
For `660bc14`, use `index.html` instead of `index.php` and omit the
previews directory (48 files). For `5590ffa`, also omit `glider-share.png`
and `glider-icon.png` (46 files). For the static `af95f0a` release also omit
`scores.php` (45 files). Release 212fc19 has 42 files, omitting
the last three images. Neither release includes the old title.png.
Check the previous release with its own manifest before a deployment;
do not mix files from the two builds.

First deployment (2026-12-17): the path was absent and returned 404.
Only after verifying the uploaded files and absence of a file or symlink
at the target, run `chmod 755 STAGE` and
`mv -nT STAGE /var/www/mcchord.net/glider` via SSH. For updates, first
verify the live tree and retain it outside the web root in a new private
same-volume backup directory, using `mv -nT` to a nonexistent child.
Do not overwrite an unknown target. Recheck checksums on the live path.
Health checks from the repository root:

```sh
curl -fsSIL https://mcchord.net/glider
curl -fsS https://mcchord.net/glider/houses.json | jq 'length, (map(.rooms) | add)'
curl -fsS https://mcchord.net/glider/source.zip | shasum -a 256
GLIDER_URL=https://mcchord.net/glider/ node Web/check-previews.mjs
GLIDER_URL=https://mcchord.net/glider/ npm --prefix Web test -- --reporter=line
```

Check PHP file hashes via SSH only. For a score-enabled release, verify
the public response with a read-only GET and do not post test entries:

```sh
curl -fsS 'https://mcchord.net/glider/scores.php?house=classic-the-house' | jq -e '(.scores | type == "array" and length <= 25)'
```

Expect 301 then 200, a matching catalog, source digest and passing
browser tests. On failure verify the exact live release, move only that
directory aside with `mv -nT` to a fresh private backup and restore the
previous directory by rename. For the initial deployment the previous
state is no directory (404). Recheck the URL and the site root.

### Safari touch checks

Run `npm --prefix Web test -- -g 'flight pads|thumb holds'` with the
local web server running. In iPhone Safari open The House, tap Play,
then hold an arrow, Energy and Fire for at least 1.5 seconds each.
Check both orientations. The pad should highlight without selecting
text. Slide off an arrow into the room, then lift. It must release
without pausing. Try a second thumb on Energy while steering.
Lift Energy and verify only steering stays active. Tap the room to
pause. Resume with no inputs held.

The packed HTML uses matching content revisions for app.js and
style.css. Check both versioned URLs when testing a cached device.

### Link previews

See [capture instructions](../../Web/README.md#house-link-previews) to
refresh the PNGs after an opening room changes. Test `index.php` on the
local PHP server and run `node Web/check-previews.mjs` before deploying.
It checks each catalog ID, name, short link, PNG size and fallback card.
Apple Link Presentation examples: [The House](../../evidence/2026-12-18/web-link-the-house.png)
and [Slumberland](../../evidence/2026-12-18/web-link-slumberland.png).

The share card and touch icon are packaged PNGs. To regenerate them
from the TV shelf vector from the repository root, use:

```sh
rsvg-convert --width=1680 --page-width=1200 --page-height=630 --left=-240 --top=0 -b "#ffca48" -s Tools/TVArtwork/Share.css -o Web/art/glider-share.png Tools/TVArtwork/Shelf1.svg
rsvg-convert --width=480 --page-width=180 --page-height=180 --left=-150 --top=0 -b "#ffca48" -s Tools/TVArtwork/Share.css -o Web/art/glider-icon.png Tools/TVArtwork/Shelf1.svg
npm --prefix Web run pack
```

Keep the title and absolute image URL in the initial HTML. Test with
`Web/tests/preview.spec.js` and check the first 2 KB of the live page:

```sh
curl -fsS --range 0-2047 -A 'Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)' https://mcchord.net/glider/
curl -fsS --range 0-2047 -A 'Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)' 'https://mcchord.net/glider/?house=classic-the-house'
curl -fsSI https://mcchord.net/glider/glider-share.png
```

Expect Open Graph and Twitter tags, and HTTP 200 with an image/png
response for the card. [Apple preview](../../evidence/2026-12-18/web-link-preview.png).
