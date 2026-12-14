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
