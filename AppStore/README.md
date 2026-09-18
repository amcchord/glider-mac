# App Store release preparation

App: **Glider PRO Retro** (`com.mcchord.glider`, Apple ID `6787770089`).
Prepared September 18, 2026 using the App Store Connect team key supplied by
AustinLand for `glider-mac`. Credentials are used in memory and are not saved here.

[Open the listing in App Store Connect](https://appstoreconnect.apple.com/apps/6787770089/distribution).

## Saved in App Store Connect

- English subtitle, description, promotional text, keywords, and copyright.
- Games category, with Action and Adventure subcategories.
- Free pricing, with the United States as the price base territory.
- Age questionnaire: Apple calculates 9+ (Brazil 10). Mild fantasy violence,
  weapons, and fear themes are declared conservatively for rubber bands,
  darts, and themed houses. Recheck against the final bundled house catalogue.
- App Review instructions and the contact already used for this app's TestFlight review.
- A substantive TestFlight description replacing the placeholder.
- Manual release. The app remains a draft; no review submission or public release occurred.
- Four iPhone screenshots (2868×1320) and four iPad screenshots (2752×2064).
  Each image was visually inspected and Apple's processing status was verified.
- Version 1.4 build `202609181938`, processed by Apple and selected for the draft.
  The selected build has an icon asset and includes the privacy manifest.

## Icon and privacy manifest

The existing icon at `GliderApp/Resources/Assets-iOS.xcassets/AppIcon.appiconset/`
is an opaque 1024×1024 PNG. Xcode's universal iOS icon slot supplies the required
device sizes. Apple takes the store icon from the selected uploaded build;
it is not a separate screenshot upload.

`GliderApp/Resources/PrivacyInfo.xcprivacy` declares no tracking, no collected
data, and app-local UserDefaults access (`CA92.1`). It is included in both app
targets. This manifest does not replace the separate App Privacy form.

## Remaining release decisions

1. Publish `support.md` and `privacy-policy.md` at a public web address and add a
   public support contact. Add the resulting URLs to the store and TestFlight
   localizations. The documents are drafts until those details are filled in.
2. Complete and publish Apple's App Privacy declaration in an authenticated
   App Store Connect browser session. The audited code supports **Data Not
   Collected**: names, high scores, preferences, and saves remain on-device;
   no analytics, advertising, account, or networking SDK was found. Apple's
   public API does not expose this form. Browser access was not available in
   this task.
3. Choose launch territories and finish any account-level agreements or trader
   declarations that Apple requires. Availability is currently unconfigured.
4. Resolve the existing distribution-rights question before declaring content
   rights or submitting. The local original Glider PRO release is GPLv2;
   the local Glider 4 `LICENSE` is MIT. The remake repository is private and
   a source-delivery plan is not recorded. Confirm the distribution plan,
   third-party house/art rights, license notices, and any required permission.
   No content-rights assertion or custom EULA was submitted by this task.

The screenshots represent the selected 1.4 interface, including keyboard
customization. Refresh them if the final interface changes before release.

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

The upload tool requires Python's `cryptography` package and a running AustinLand.
It skips identical completed images, preserves unrelated images, and refuses
to replace differing uploads automatically. Only draft versions are supported.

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
