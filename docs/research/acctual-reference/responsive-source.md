# Acctual responsive source audit

Observed on 2026-12-14. [V] The served HTML and its inline CSS were inspected for all **89 distinct public responses** in the [route audit](routes.md), including both HTTP 404 responses. The three redirect aliases inherit their destinations' layout. The scan extracted viewport-width media queries from each response. Framer's page-level breakpoint metadata was also opened on 22 representative URLs. These are source observations. Browser recordings and visual checks provide runtime evidence.

## Viewport ranges by template

Widths below use integer CSS pixels. Each range starts with the first integer width at which the new variant applies. For example, the homepage's tablet rule ends at `1099.98px`, and its desktop rule begins at `1100px`.

| Family | Responses | Page-level width ranges | Additional inline thresholds |
| --- | ---: | --- | --- |
| Main marketing pages | 7 | ≤799, 800–1099, ≥1100 | — |
| Blog index | 1 | ≤809, 810–1199, ≥1200 | 800 and 1100 |
| Older blog index and error page | 3 | ≤809, 810–1199, ≥1200 | — |
| Privacy and Terms | 2 | ≤799, 800–1199, ≥1200 | 810 |
| Invoice templates | 1 | ≤799, 800–1099, 1100–1799, ≥1800 | — |
| Transfer corridors, stablecoin and USDC | 23 | ≤809, 810–1199, 1200–1799, ≥1800 | — |
| USDT | 1 | ≤809, 810–1199, 1200–1439, 1440–1979, ≥1980 | — |
| Exporters | 1 | ≤629, 630–799, 800–1199, 1200–1439, 1440–1979, ≥1980 | 810 |
| Blog articles | 50 | ≤629, 630–799, 800–1199, 1200–1439, 1440–1979, ≥1980 | — |

The marketing family comprises the homepage, agency, freelancer, pricing, FreshBooks comparison, migration, and free-invoice-software pages. The two 404s use the older blog index's viewport range. The transfer-corridor family spans every published direction. [Homepage](https://www.acctual.com/) · [Pricing](https://www.acctual.com/pricing) · [Migration](https://www.acctual.com/altitude) · [Older index](https://www.acctual.com/blog-old) · [Branded 404](https://www.acctual.com/404) · [US-to-UK corridor](https://www.acctual.com/locations/us-to-uk)

The extra thresholds come from rules embedded alongside the page ranges. At 810px the exported legal and exporter sources apply a shared component rule. The blog index has shared component rules at 800px and 1100px around its own 810px and 1200px boundaries. [Blog index](https://www.acctual.com/blog) · [Privacy](https://www.acctual.com/privacy) · [Terms](https://www.acctual.com/terms) · [Exporters](https://www.acctual.com/exporters)

The templates landing adds an extra-wide variant at 1800px. USDT and the editorial template use distinct 1440px and 1980px variants. Blog articles also split compact widths at 630px. [Templates](https://www.acctual.com/invoice-templates) · [USDC](https://www.acctual.com/usdc-invoicing) · [USDT](https://www.acctual.com/usdt-invoicing) · [Editorial example](https://www.acctual.com/blog/video-film-production-invoices)

The adjacent integer widths for checking all authored boundaries are 629/630, 799/800, 809/810, 1099/1100, 1199/1200, 1439/1440, 1799/1800, and 1979/1980. The widths apply to the templates listed above. Within any single range, content can still reflow as the viewport changes.
