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

The footer links to `/privacy`, the notice for the internal app build. On static hosts, serve that route from `privacy.html`. App Store submissions require the published privacy policy for the signed public build.

The [web tokens](src/app/tokens.css) control typography, color, spacing, shape, and motion. The [reference mapping](../../docs/research/acctual-reference/design-tokens.md) records the measured choices and the source for the font.

## Product media

- The desktop hero uses original ImageGen cutouts of a receipt and pencil, and a cardholder and coins. The transparent WebPs are loaded by CSS at 1100 CSS px and wider.
- The forecast illustration comes from a 1206 × 2622 capture of the Tallylane Debug app on the iOS 27.2 iPhone Simulator. It shows the same synthetic scenario as the [worked web example](src/landing/forecast-example.ts). The 8,500,000 VND subtotal includes four expenses, with two estimated. Parking is unresolved.
- The player uses a 1920 × 1080 H.264/AAC copy of the 74.5-second [4K product demo](../../docs/demo/tallylane-product-demo.mp4), a smaller copy of the [original poster](../../docs/demo/tallylane-product-demo-poster.webp), and Vietnamese captions from the [demo timeline](../../docs/demo/timeline.json). See the [demo package](../../docs/demo/README.md) for the music credit and recording evidence.
- The six [feature GIFs and stills](public/media/features) are cropped from the approved 4K edit. Each GIF loads when its preview enters the viewport and stops when it leaves. The still remains visible when system Reduce Motion is enabled, and a button lets the reader play or stop each example. To regenerate the crops from the repository root, run `python3 apps/web/scripts/render-feature-gifs.py` with FFmpeg and `cwebp` installed.

### Verification

The [web feature preview QA](../../docs/qa/web-feature-preview.md) covers the homepage player and six motion previews.

The static build, lint, typecheck, and six web unit tests pass. The browser matrix records the viewport coverage, playback, motion preferences, and evidence disclosure checks.
