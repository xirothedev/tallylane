# Tallylane landing

The Vietnamese landing at `/` opens with a centered planning proposition and the product demo, followed by a worked synthetic household forecast and a native iPhone capture. The `/features` page shows six focused examples in a paired grid. The native player, worked forecast, and feature stills are available before client JavaScript runs.

## Local review

Run these commands from `apps/web` with the repository's Bun dependencies installed.

```sh
bun run dev
bun run lint
bun run typecheck
bun run test
bun run build
```

The production build validates the canonical [release data](../../docs/handoffs/release-data.v1.json) against its schema, then writes the static site to `out/`. Serve it at the site root and map unknown paths to `404.html` with HTTP status 404. The preview carries `noindex, nofollow` metadata. For hosted private review, configure access at the hosting layer.

The sample forecast rows live in [forecast-example.ts](src/landing/forecast-example.ts) and the Vietnamese copy in [vi.ts](src/landing/vi.ts). Release availability is independent of the example. Store and public capability claims follow the [launch handoff](../../docs/handoffs/web-landing.md). The [implementation plan](../../docs/plans/web-landing.md) describes the design and verification targets.

The footer links to `/privacy`, the notice for the internal app build. On static hosts, serve that route from `privacy.html`. Before using it as the App Store Privacy Policy URL, publish the policy for the signed public build using the publisher, contact, and data-handling details in the [App Store review plan](../../docs/plans/app-store-review.md).

The [web tokens](src/app/tokens.css) control typography, color, spacing, shape, and motion. The [reference mapping](../../docs/research/acctual-reference/design-tokens.md) records the measured choices and the source for the font.

## Product media

- The desktop hero uses original ImageGen cutouts of a receipt and pencil, and a cardholder and coins. The transparent WebPs are loaded by CSS at 1100 CSS px and wider.
- The forecast illustration is a 1206 × 2622 capture from the Tallylane Debug app on the iOS 27.2 iPhone Simulator with Xcode 27.2. The [capture fixture](../ios/Tallylane/Presentation/SyntheticForecastLandingView.swift) supplies five upcoming expenses to the existing deterministic forecast calculator. Its 8,500,000 VND subtotal counts four expenses, including two estimates. Parking is unresolved. When updating these amounts, update both the native fixture and [worked web example](src/landing/forecast-example.ts).
- The player uses a 1920 × 1080 H.264/AAC copy of the 74.5-second [4K product demo](../../docs/demo/tallylane-product-demo.mp4), a smaller copy of the [original poster](../../docs/demo/tallylane-product-demo-poster.webp), and Vietnamese captions from the [demo timeline](../../docs/demo/timeline.json). See the [demo package](../../docs/demo/README.md) for the music credit and recording evidence.
- The six [feature GIFs and stills](public/media/features) are cropped from the approved 4K edit. Each GIF loads when its preview enters the viewport and stops when it leaves. The still remains visible when system Reduce Motion is enabled, and a button lets the reader play or stop each example. To regenerate the crops from the repository root, run `python3 apps/web/scripts/render-feature-gifs.py` with FFmpeg and `cwebp` installed.

### Recapture the iPhone forecast illustration

From the repository root, build on a QA iPhone Simulator, select its UUID from `xcrun simctl list devices available`, and set `LANDING_SIM` to that UUID.

```sh
Tools/ios.sh build --device "Tallylane QA 27.2" --jobs 1
xcrun simctl bootstatus "$LANDING_SIM" -b
xcrun simctl install "$LANDING_SIM" DerivedData/iPhone/Build/Products/Debug-iphonesimulator/Tallylane.app
xcrun simctl ui "$LANDING_SIM" appearance dark
xcrun simctl status_bar "$LANDING_SIM" override --time '09:41' --dataNetwork wifi \
  --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
  --batteryState discharging --batteryLevel 100
xcrun simctl launch --terminate-running-process "$LANDING_SIM" dev.xirothedev.tallylane \
  --synthetic-forecast-landing -AppleLanguages '(vi)' -AppleLocale vi_VN
```

Wait for the five expense rows and the suggestion to appear, then capture and encode the screen.

```sh
xcrun simctl io "$LANDING_SIM" screenshot /tmp/tallylane-forecast-ios.png
cwebp -resize 900 0 -q 91 -m 6 -sharp_yuv /tmp/tallylane-forecast-ios.png \
  -o apps/web/public/media/tallylane-forecast-iphone.webp
cwebp -resize 600 0 -q 91 -m 6 -sharp_yuv /tmp/tallylane-forecast-ios.png \
  -o apps/web/public/media/tallylane-forecast-iphone-600.webp
xcrun simctl status_bar "$LANDING_SIM" clear
```

### Verification

The [web feature preview QA](../../docs/qa/web-feature-preview.md) covers the homepage player and six motion previews.

On December 14, 2026, the web static export, lint, typecheck, and five unit tests passed. Chromium verified reflow from 320 to 1980 CSS px at 16 viewport widths, focus movement to both in-page destinations, and opening and closing the forecast evidence with the keyboard. The browser loaded the poster before playback and played the 1080p video with the Vietnamese caption track available. The exported MP4 decoded end to end and retained the original AAC stream.

On the iOS 27.2 iPhone Simulator, the new landing fixture UI test verified the Vietnamese subtotal and opened the underlying rent evidence. Three tests for the existing diagnostic preview passed. Its Vietnamese accessibility-size test failed while looking for the incomplete-state notice. The capture and UI checks used Simulator.
