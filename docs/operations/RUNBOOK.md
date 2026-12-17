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

The Watch is standalone, not embedded in Glider-iOS. Use the Watch or TV
scheme to Run on a development device. Do not use the iOS upload script for
these targets. Verify control release, audio routing, suspend and Continue on
hardware before distribution. TV checkpoints use purgeable local caches.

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
