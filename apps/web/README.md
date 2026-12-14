# Tallylane landing

The Vietnamese landing preview shows a worked, synthetic example of preparing for expenses before spending. The forecast, evidence disclosure, and suggestion are readable before any client JavaScript runs.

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

## Preview verification on December 14, 2026

- The web workspace passed typecheck, lint, and the five-test suite. The production export served the landing with HTTP 200 and the custom error page with HTTP 404. An isolated build with an available release and a missing store record failed validation before output.
- Chromium checked widths of 320, 390, 768, 1024 and 1440 CSS px, plus 720 CSS px to check reflow at half the 1440 px desktop viewport. The forecast amounts and both navigation actions fit at each width. The forecast action moved focus to the example. Enter and Space operated the source disclosure, and the forecast, disclosure and suggestion continued to work with page scripts blocked.
- Safari loaded the Vietnamese page and opened the source disclosure by keyboard. Chromium emulated Reduced Motion and reported automatic scrolling. Selected palette pairs measured at least 6:1 for the supporting text, primary CTA, forecast total and the missing-data label. These checks cover selected desktop browser paths. Screen-reader speech and native mobile devices remain unverified.
- The uncompressed localhost preview loaded in approximately 4 seconds on Chromium's Slow 4G preset with about 525 KiB transferred and only same-origin requests. The desktop and mobile screenshots are delivered separately as `tallylane-landing-desktop.png` and `tallylane-landing-mobile.png`.
