# App Store release preparation

App: **Glider PRO Retro** (`com.mcchord.glider`, Apple ID `6787770089`).
Updated for **version 1.5** (portrait + landscape iPhone, iPad, and iPhone Duo
support, `"How to fly"` guide, imported house rename/delete, dark launch screen,
game controller capability declaration, and in-app `Licenses & Credits` viewer).
Credentials are used in memory and are not saved in this repository.

[Open the listing in App Store Connect](https://appstoreconnect.apple.com/apps/6787770089/distribution).

## Prepared metadata & app capabilities (1.5)

- English subtitle, description, promotional text, keywords, copyright, and
  App Review notes updated in `AppStore/metadata/en-US.json` to match 1.5
  (portrait + landscape on iPhone and iPad, iPhone Duo poses, `"How to fly"`,
  imported house management, and in-app Licenses & Credits).
- `GliderApp/Info-iOS.plist` declares `GCSupportedGameControllers`
  (`ExtendedGamepad`, `MicroGamepad`) and uses `LaunchBackground` (`#1C1C21`)
  in `UILaunchScreen` to avoid a white cold-launch flash.
- Both `GliderApp/Info.plist` and `GliderApp/Info-iOS.plist` reference both
  Glider PRO (GPLv2) and Glider 4 (MIT) in `NSHumanReadableCopyright`, and
  `GliderApp/Sources/SharedUI/LicensesView.swift` exposes the bundled
  `GliderPRO-GPLv2.md` and `Glider4-MIT.txt` notices in-app.
- Games category (Action and Adventure), Free pricing, 9+ age rating draft, and
  manual release remain configured in App Store Connect (draft only; no review
  submission or public release has occurred).

## Icon and privacy manifest

The existing icon at `GliderApp/Resources/Assets-iOS.xcassets/AppIcon.appiconset/`
is an opaque 1024×1024 PNG. Xcode's universal iOS icon slot supplies the required
device sizes. Apple takes the store icon from the selected uploaded build;
it is not a separate screenshot upload.

`GliderApp/Resources/PrivacyInfo.xcprivacy` declares no tracking, no collected
data, and app-local UserDefaults access (`CA92.1`). It is included in both app
targets. This manifest does not replace the separate App Privacy form.

## Remaining release gates (TODO before public App Store submission)

1. **Public support contact & live URLs (TODO):** Publish `AppStore/support.md`
   and `AppStore/privacy-policy.md` at live public web URLs, replace the
   placeholder support notice in both files with a real public support email/URL,
   and enter those URLs in App Store Connect and TestFlight localizations.
2. **GPLv2 & content-rights legal sign-off (TODO — P0 public release gate):**
   Resolve the distribution-rights question before submitting publicly to the
   App Store or asserting content rights. The original Glider PRO release is
   GPLv2 (Section 6 conflicts with App Store DRM/terms without upstream
   permission or dual-licensing from John Calhoun, and Section 3 requires
   corresponding source delivery alongside binary releases); the Glider 4
   repository is MIT; third-party classic house authors' redistribution rights
   must also be confirmed. No content-rights assertion or custom EULA has been
   submitted.
3. **Refresh 1.5 screenshots & build selection:** Re-run
   `AppStoreScreenshotTests` on the current 1.5 UI (replacing the prior 1.4
   `202609181938` screenshots/build selection) and upload via
   `Tools/upload_app_store_screenshots.py` + `Tools/testflight.sh`.
4. **App Privacy form & territories:** Complete and publish Apple's App Privacy
   declaration (**Data Not Collected**) and configure launch territories and
   agreements in an authenticated App Store Connect browser session.

## Reproduce screenshots

The capture test launches the actual app, without fabricated gameplay images.
`-autoKeyboardAttached 0` selects the normal touch layout for simulator captures.

```bash
cd GliderApp
xcodegen generate
TEST_RUNNER_GLIDER_CAPTURE_APP_STORE=1 xcodebuild \
  -project Glider.xcodeproj -scheme Glider-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' \
  -derivedDataPath ../DerivedData/AppStore \
  -only-testing:GliderMobileUITests/AppStoreScreenshotTests \
  -resultBundlePath ../DerivedData/AppStore-iPhone-new.xcresult test
```

Repeat with the 13-inch iPad simulator. Export each result's attachments, then
normalize XCTest's EXIF rotation without resizing the pixels:

```bash
xcrun xcresulttool export attachments \
  --path DerivedData/AppStore-iPhone-new.xcresult \
  --output-path /tmp/glider-store-iphone-new
swift Tools/normalize_app_store_screenshots.swift \
  /tmp/glider-store-iphone-new AppStore/screenshots/iphone-6.9
```

The upload tool requires Python's `cryptography` package and either a running
AustinLand daemon or `ASC_KEY_PATH` / `ASC_KEY_ID` / `ASC_ISSUER_ID` (or
`GLIDER_ASC_RELEASE_KEY=1`). It skips identical completed images, preserves
unrelated images, and refuses to replace differing uploads automatically. Only
draft versions are supported.

```bash
python3 Tools/upload_app_store_screenshots.py \
  c6344b38-fb99-405e-b089-28c858ad1704 APP_IPHONE_67 \
  AppStore/screenshots/iphone-6.9
python3 Tools/upload_app_store_screenshots.py \
  c6344b38-fb99-405e-b089-28c858ad1704 APP_IPAD_PRO_3GEN_129 \
  AppStore/screenshots/ipad-13
```

Despite the historical API enum names, these are the current large-phone and
large-iPad screenshot groups. Other required sizes inherit from these groups.

## References

- [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
- [How Apple obtains the app icon](https://developer.apple.com/help/app-store-connect/manage-app-information/add-an-app-icon)
- [App Privacy declaration](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy)
- [UserDefaults privacy reason codes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
- [Apple intellectual-property review requirements](https://developer.apple.com/app-store/review/guidelines/#intellectual-property)
