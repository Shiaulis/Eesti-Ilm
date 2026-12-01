# App Store screenshots

The App Store screenshots live in `fastlane/screenshots/en-US/` (`en-US` only). Update the table below whenever a file changes.

## The set

| File | Slot | Device and display | Orientation | Pixels | Screen |
| --- | --- | --- | --- | --- | --- |
| `1_iphone69_1_forecasts.jpg` | iPhone 6.9" | iPhone 18 Pro Max | Portrait | 1320 × 2868 | Forecasts, top of the list |
| `1_iphone69_2_forecasts_days.jpg` | iPhone 6.9" | iPhone 18 Pro Max | Portrait | 1320 × 2868 | Forecasts, later days |
| `1_iphone69_3_settings.jpg` | iPhone 6.9" | iPhone 18 Pro Max | Portrait | 1320 × 2868 | Settings |
| `2_ipad13_1_forecasts.jpg` | iPad 13" | iPad Pro 13-inch | Portrait | 2064 × 2752 | Forecasts, top of the list |
| `2_ipad13_2_forecasts_days.jpg` | iPad 13" | iPad Pro 13-inch | Portrait | 2064 × 2752 | Forecasts, later days down to the data credit |
| `2_ipad13_3_settings.jpg` | iPad 13" | iPad Pro 13-inch | Portrait | 2064 × 2752 | Settings |
| `3_iphoneduo_1_forecasts.jpg` | iPhone Duo | iPhone Duo, inner | Portrait | 2007 × 2853 | Forecasts, top of the list |
| `3_iphoneduo_2_forecasts_days.jpg` | iPhone Duo | iPhone Duo, inner | Portrait | 2007 × 2853 | Forecasts, later days |
| `3_iphoneduo_3_settings.jpg` | iPhone Duo | iPhone Duo, inner | Portrait | 2007 × 2853 | Settings |
| `3_iphoneduo_4_folded_forecasts.jpg` | iPhone Duo | iPhone Duo, outer (folded) | Portrait | 1398 × 2034 | Forecasts, top of the list |
| `3_iphoneduo_5_folded_forecasts_days.jpg` | iPhone Duo | iPhone Duo, outer (folded) | Portrait | 1398 × 2034 | Forecasts, later days |
| `3_iphoneduo_6_folded_settings.jpg` | iPhone Duo | iPhone Duo, outer (folded) | Portrait | 1398 × 2034 | Settings |

## Accepted sizes

From Apple's [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/). Landscape is the same size turned. No alpha channel.

| Slot | Portrait sizes App Store Connect accepts |
| --- | --- |
| iPhone 6.9" (Dynamic Island, large display) | 1260 × 2736, 1290 × 2796, 1320 × 2868 |
| iPad 13" | 2064 × 2752, 2048 × 2732 |
| iPhone Duo, outer display | 1398 × 2034 (landscape 2034 × 1398) |
| iPhone Duo, inner display | 2007 × 2853 (landscape 2853 × 2007) |

## Rules

- Plain captures: no frames or added text, light appearance, `en-US`, live data.
- Status bar at 09:41 with full signal.
- No home indicator line. Never edit pixels to remove it.
- No mid-scroll framing: a section header sits cleanly under the navigation bar.
- JPEG under 600 KB (project rule), no transparency.

## Capture

1. **Simulator.** Never change or reboot the owner's simulators. Clone the one you need (`xcrun simctl clone <udid> "<name>"`): iPhone 18 Pro Max, iPad Pro 13-inch (M5) or iPhone Duo. A booted simulator cannot be cloned; create a new one instead:

   ```sh
   xcrun simctl list runtimes
   xcrun simctl create "Screenshots Duo" com.apple.CoreSimulator.SimDeviceType.iPhone-Duo <runtime id>
   ```

   For iPhone Duo, an "Incompatible device" error means you picked the wrong iOS runtime; try the other one listed.

2. **Clock and region.** Boot it, then set a 24-hour clock (so the status bar reads 09:41, not 9:41), the region and light appearance. Reboot for the settings to apply.

   ```sh
   xcrun simctl boot <udid> && xcrun simctl bootstatus <udid>
   xcrun simctl spawn <udid> defaults write -g AppleICUForce24HourTime -bool true
   xcrun simctl spawn <udid> defaults write -g AppleLanguages -array en-US
   xcrun simctl spawn <udid> defaults write -g AppleLocale en_US
   xcrun simctl shutdown <udid> && xcrun simctl boot <udid> && xcrun simctl bootstatus <udid>
   xcrun simctl ui <udid> appearance light
   ```

3. **App.** Build, then reinstall (a clone keeps app data, and the rating prompt can cover the screen).

   ```sh
   xcodebuild build -project EstonianWeather.xcodeproj -scheme EstonianWeather -destination 'generic/platform=iOS Simulator' -derivedDataPath build/screenshots CODE_SIGNING_ALLOWED=NO
   xcrun simctl uninstall <udid> com.shiaulis.EstonianWeather
   xcrun simctl install <udid> build/screenshots/Build/Products/Debug-iphonesimulator/EstonianWeather.app
   xcrun simctl status_bar <udid> override --time 09:41 --dataNetwork wifi --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
   xcrun simctl launch <udid> com.shiaulis.EstonianWeather -AppleLanguages "(en-US)" -AppleLocale en_US
   ```

4. **Fold or unfold (iPhone Duo).** A newly created Duo starts folded. Change it with the **Closed** / **Open** buttons in Device Hub (there is no `simctl` command), in the window of your simulator, not the owner's. For unfolded portrait, press **Rotate Right**, then relaunch the app so the large title returns.
5. **Scroll.** Use Xcode MCP device interaction: `mt [x y1] 2.0 [x y2] 1.0 [x y2] 0.3` (a short first duration becomes a flick). It reaches only the Duo's outer display; unfolded, drag inside the Device Hub window. For the later-days shot, read the UI hierarchy and adjust until the "day after tomorrow" header cell has the same `y` as the first header has at rest (82 pt on the outer display).
6. **Screenshot.** For iPhone Duo, choose the display: `primary` is outer, `primary-1` is inner.

   ```sh
   xcrun simctl io <udid> screenshot shot.png                      # iPhone, iPad
   xcrun simctl io <udid> screenshot --display=primary shot.png    # Duo, folded
   xcrun simctl io <udid> screenshot --display=primary-1 shot.png  # Duo, unfolded
   ```

7. **Look at every image.** On the outer display, a newly created simulator captured with `simctl io` showed no home indicator (iOS 27.2, EES-151), while captures from another simulator did. If it appears and you cannot get rid of it, keep it and say so here and in the PR.
8. **Convert.** Lower the quality (starting at 90) until the file is under 600,000 bytes, then check it:

   ```sh
   sips -s format jpeg -s formatOptions 90 shot.png --out fastlane/screenshots/en-US/<name>.jpg
   sips -g pixelWidth -g pixelHeight -g hasAlpha fastlane/screenshots/en-US/<name>.jpg
   ```

9. **Clean up.** `xcrun simctl delete <udid>` for every simulator you cloned or created.

## Naming and order

- `<prefix>_<device>_<number>_<screen>.jpg`. Files sort in display order.
- Prefix `1_` is iPhone, `2_` iPad, `3_` iPhone Duo. Duo `1`–`3` are unfolded, `4`–`6` folded.
- fastlane picks the App Store slot from the pixel size, not the name. All four Duo sizes go into one set.

## Uploading

Only when the owner asks. Run the [App Store metadata](../.github/workflows/app-store-metadata.yml) workflow on `master` with `upload: screenshots` (or `both` / `all`) and the version. It replaces **every** screenshot on that version. It runs `fastlane screenshots`, which uses the screenshot resources Apple deprecated in App Store Connect API 4.5.1.

Not verified yet: whether App Store Connect accepts folded and unfolded Duo sizes in one set. If it refuses, note it here; the owner then picks one.

## Known differences

Fix these at the next retake:

- Unfolded Duo shots read 9:41 instead of 09:41.
- `3_iphoneduo_1` has the small title.
- Mid-scroll framing: `1_iphone69_2`, `2_ipad13_2`, `3_iphoneduo_2`.
- The iPad shots show the window resize handle in the bottom-right corner.
- The iPhone and iPad Settings shots show the data credit without its final period, unlike the current app.

## Header image

The App Store "Header and Search Results" creative asset: one **universal** image, used as the product page header and, through **Use header asset in search results**, in search results. The App Store shows it only on iOS and iPadOS 27 or later.

| | |
| --- | --- |
| Image | `fastlane/creative/en-US/header.png` |
| Source | `ReleaseRelatedInfo/AppStoreHeader/header.html` (uses its local `icon-square-864.png` and `nunito-800.woff2` copies, plus `1_iphone69_1_forecasts.jpg`) |
| Format | 16:9, 5244 × 2950, PNG, no alpha |
| Art safe area | 1402 × 962 at x 1921, y 660: Apple asks to keep key artwork inside it |

Sizes are from Apple's [creative assets specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications/).

The current image does not fit the safe area: the wordmark is below it, the left edge of the app icon is outside it, and the phone runs past its right and bottom edges. Those parts may be cropped on some devices, so check **Preview** in App Store Connect before submitting.

### Re-render

After changing the source or retaking `1_iphone69_1_forecasts.jpg`, render with Google Chrome from the repo root. Keep the GPU on: `--disable-gpu` clips the phone's shadow to a hard rectangle.

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars --allow-file-access-from-files --force-device-scale-factor=2 --window-size=2622,1475 --virtual-time-budget=3000 --screenshot="$PWD/fastlane/creative/en-US/header.png" "file://$PWD/ReleaseRelatedInfo/AppStoreHeader/header.html"
sips -g pixelWidth -g pixelHeight -g hasAlpha fastlane/creative/en-US/header.png
```

### Upload

Only when the owner asks. Run the same workflow with `upload: header` (`all` is metadata, screenshots and header; `both` leaves the header out). It runs `fastlane header version:X.Y.Z` ([`fastlane/header_upload.rb`](../fastlane/header_upload.rb)), which:

- needs an editable version and an API key with the Account Holder, Admin or App Manager role;
- uploads the image to the app's [asset library](https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library), or reuses the upload of the same file;
- replaces the version's `en-US` header and search results placements with it;
- submits nothing for review.

The API has no "use header asset in search results" switch: the lane places the same image as `PRODUCT_PAGE_HEADER_ASSET` and as `APP_STORE_SEARCH_RESULTS_ASSET`. Earlier images stay in the asset library.

Not run against App Store Connect yet. After the first run, check the version's **Header and Search Results** tab.
