# Tallylane web landing plan

The first deliverable is a reviewable Vietnamese landing page at `/` in [apps/web](../../apps/web/README.md). Use the existing Next.js App Router, TypeScript, Tailwind and Bun workspace. The page demonstrates the value of planning for upcoming spending with synthetic data. It builds independently of the iOS app and API. Start with local review and plan for a private preview when a host is selected.

The starter passed `bun run lint` on 2026-12-14. Its production build stopped on the Google Fonts requests for Geist and Geist Mono. Use a system font stack or licensed, bundled fonts in the landing layout so those network requests leave the build path.

## Page design

Use the [Acctual study](../research/acctual-reference/README.md) for pacing and hierarchy. Give the opening a restrained navigation bar, a large Vietnamese headline, and a forecast the reader can understand at a glance. Use the owned Tallylane mark, a quiet light background, ink text, and a restrained mint accent. Set Vietnamese-friendly type and align figures with tabular numerals. Build the product illustration from selectable HTML. A single-column composition on mobile becomes a summary and breakdown side by side when both fit comfortably.

| Section | What the reader sees or does |
| --- | --- |
| Navigation | Tallylane identity, a link to the Features page, and a jump to the video. |
| Hero | “Biết cần chừa bao nhiêu trước khi chi.” Center the heading and supporting line above one primary forecast action and a secondary jump to the video. Stage the player on a pale background. On wide screens, place the original receipt and cardholder photographs along the outer edges. |
| Worked example | “Dự kiến cần chừa đến cuối tháng” with a synthetic total of 8.500.000 ₫. Rent of 6.000.000 ₫ and tuition of 2.000.000 ₫ are known amounts. Electricity of 350.000 ₫ and water of 150.000 ₫ are estimates. A disclosure explains the amounts and their basis. A missing-input state reads “Cần bổ sung” and contributes no invented amount. |
| One practical suggestion | Show how the user can plan around the 8.000.000 ₫ in confirmed bills and update the utilities estimates when the bills arrive. Present optional motion as user-initiated playback after the static example works. |
| How it works and FAQ | Connect recurring expenses, the forecast breakdown, and practical suggestions. Answer what goes into the estimate, how uncertainty appears, and where to see the underlying figures. Keep transaction history as an input to this story. |
| Availability and footer | Render release status from the public dataset. Add Privacy, Terms, and Support destinations once their content and ownership are approved. |

The example uses the **Remaining spending estimate**. The **Monthly spending forecast** also includes actual spending already recorded during the month. AI proposes candidates and explains checked figures. The example total is calculated from its synthetic input rows with integer VND arithmetic. Future public feature copy follows release evidence. [Product specification](../../PRODUCT.md#forecasts) · [Glossary](../../GLOSSARY.md#spending-and-forecasts)

## Build sequence

1. **Replace the starter screen.** Build the responsive landing at `src/app/page.tsx` and set Vietnamese document language, layout, metadata, and owned icon. Organize the page around the opening and example first, then extend the same typography and spacing to the rest of the page.
2. **Render the example and static interactions.** Keep a single typed synthetic fixture with known, estimated, and missing states. Use anchor navigation, native disclosure elements, visible focus, and text labels for status. Use CSS for light transitions with a Reduced Motion path. Self-host or bundle any approved font and media. Use script-based behavior only where the experience needs it.
3. **Validate release data during the build.** Read the canonical [release bundle](../handoffs/release-data.v1.json) against its [Draft 2020-12 schema](../handoffs/release-data.schema.v1.json) before invoking the Next.js build. Ajv 8 in Draft 2020-12 mode with format validation is the proposed web development dependency. Fail the build on schema errors. Keep the fixture independent from release data. Resolve feature IDs through Vietnamese copy with an English-ready structure. The current unverified bundle gives the preview an unconfirmed release state. The App Store link and platform or feature claims follow the verified records. [Ajv JSON Schema support](https://ajv.js.org/json-schema.html) · [Ajv format validation](https://ajv.js.org/guide/formats.html)
4. **Produce a portable preview.** Use the App Router static export to produce `apps/web/out/`, including a local 404 experience. Serve the directory for review. Keep preview HTML out of search indexing. Hosted private review uses the chosen host's access controls. Public canonical URLs, sitemap and language alternates depend on the approved domain and actual published routes. [Next.js static exports](https://nextjs.org/docs/app/guides/static-exports) · [Landing handoff](../handoffs/web-landing.md)

## Acceptance for the first web build

- The hero states the planning benefit immediately and its primary action reaches the example. The forecast total, known and estimated rows, and the suggestion can be understood with JavaScript disabled.
- Review at 320, 390, 768, 1024 and 1440 CSS px and at 200% zoom. Check visible keyboard focus, navigable disclosures, contrast, accessible names, and Reduced Motion. Use Chromium and Safari coverage where available. Preserve legibility of Vietnamese diacritics and aligned amounts on the widest and narrowest layouts.
- Serve the built output and verify `/`, the real HTTP 404 status on an unknown URL, the preview's indexing metadata, and requests on first load. Keep initial requests same-origin with small optimized assets. Measure initial transfer size on a throttled connection. Set optional media to load on demand.
- Run the web workspace lint and production build. Check that invalid release data fails before output and the current unverified dataset produces the right availability state. Capture one desktop and one mobile screenshot and record the actual browser checks performed.

## Product demo and feature examples

The homepage plays the full, captioned demo with its soundtrack near the top, at the reader's request. A button over the poster hands playback to the browser's native controls. The `/features` route pairs six short illustrations in equal columns and stacks them on narrow screens. The examples cover photo entry, draft completion, Search, Task completion, an Agent-drafted Automation, and sample approval and results. Each panel begins as a still. Motion starts when the panel is in view, can be stopped, and stays off by default with Reduce Motion. The preview labels the flows as demonstrations using sample data. [Web media workflow](../../apps/web/README.md#product-media)

## Public release

Publication follows approval of the publishing entity, domain, Privacy, Terms and Support destinations, and evidence for each platform claim and App Store destination. Verify HTTPS, redirects, crawl and preview metadata, and host 404 behavior on the approved deployment. Record the build artifact and rollback step. Forms, analytics, and third-party embeds have separate approval in the web handoff. [Launch checklist](../handoffs/web-landing.md)

## Deployment and discovery decisions (2026-12-15)

The landing deploys from the `tallylane-web` Vercel project at `tallylane.resonance.io.vn` (Cloudflare CNAME, DNS only). Production deploys follow `main`; previews require a pull request that targets `main`. Both are skipped when no landing input changed.

Indexing is enabled for `/` and `/features` before the launch checklist in the [web handoff](../handoffs/web-landing.md) is complete, by the owner's decision on 2026-12-15. The privacy notice remains `noindex` until the signed-build policy replaces the internal preview notice. Privacy, Terms, and Support destinations and per-claim evidence are still required before the site is treated as publicly launched.

SEO/GEO coverage: canonical URLs, `vi`/`en`/`x-default` alternates, English mirrors under `/en`, `robots.txt`, `sitemap.xml`, `llms.txt`, a 1200×630 social card, and evidence-based JSON-LD (Organization, WebSite, SoftwareApplication, FAQPage, VideoObject, breadcrumbs). App Store offers and download links are added only after the release bundle is verified.
