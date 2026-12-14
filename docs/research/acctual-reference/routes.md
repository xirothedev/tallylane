# Acctual public route audit

Observed on 2026-12-14. [V] marks a retrieved public document, response, or link. An observed product claim reflects what the source says. Consult the [Tallylane web handoff](../../handoffs/web-landing.md) for Tallylane release and publishing requirements.

## Page structures

| Page family | Observation |
| --- | --- |
| Homepage | Header and migration banner lead into a centered benefit and product-art hero. The page places credibility near the fold, then uses audience cards, a problem-to-solution sequence, alternating feature demonstrations, an integration and security block, a closing CTA, an FAQ, and a link-rich footer. [Homepage](https://www.acctual.com/) |
| Audience landings | The freelancer and agency pages use the same progression from audience-specific hero to pain points, illustrated workflows, final CTA, and FAQ. The agency page emphasizes reconciliation and the freelancer page emphasizes invoice creation and reminders. The exporter page has its own country and currency story. [Freelancers](https://www.acctual.com/freelancer-invoicing) · [Agencies](https://www.acctual.com/agency-invoicing) · [Exporters](https://www.acctual.com/exporters) |
| Pricing and comparisons | Pricing introduces a dense comparison matrix early, then returns to shorter feature modules, proof, a closing CTA, and FAQ. FreshBooks has a single-competitor page in the same broad family. [Pricing](https://www.acctual.com/pricing) · [FreshBooks comparison](https://www.acctual.com/freshbooks-alternative) |
| Templates | Concrete download choices appear near the top. The remaining page adds a field guide, industry links, post-send context, a comparison section, CTA, and FAQ. [Templates](https://www.acctual.com/invoice-templates) |
| Stablecoin landings | The three pages form a related family. Their long-form sequence combines a product hero, explainer, steps, comparison, supported networks or assets, payout and customization demos, and FAQ. [Stablecoins](https://www.acctual.com/stablecoin-invoicing) · [USDC](https://www.acctual.com/usdc-invoicing) · [USDT](https://www.acctual.com/usdt-invoicing) |
| Transfer corridors | Country pair in the hero, local transfer context, mechanism, comparison with wires, concrete use cases, trust, FAQs, and footer. Treat these as a reusable route template with localized content and country-specific exceptions. [US to UK](https://www.acctual.com/locations/us-to-uk) · [UK to US](https://www.acctual.com/locations/uk-to-us) |
| Editorial and legal | The blog index leads to a shared article shell with date or author, prominent heading, long readable body, related product links, and a footer. Article topics include invoicing, freelance work, platform comparisons, cross-border transfers and stablecoins. Privacy and Terms use dedicated long-form pages. [Blog](https://www.acctual.com/blog) · [Article example](https://www.acctual.com/blog/video-film-production-invoices) · [Privacy](https://www.acctual.com/privacy) · [Terms](https://www.acctual.com/terms) |
| Migration | The announcement combines a dedicated signup CTA, founder video, feature grid, offer block and operational FAQ. Signup shifts to Altitude. The FAQ explains that account data does not carry over automatically and that Altitude has its own business verification. [Migration landing](https://www.acctual.com/altitude) · [Announcement article](https://www.acctual.com/blog/acctual-joins-altitude) |

The extracted markup includes duplicate text and footers for responsive variants. Count distinct visible sections when using these structures. The [responsive source audit](responsive-source.md) lists the viewport ranges by template. Browser motion and authenticated account observations require separate evidence.

## Login and support handoffs

| Entry point | Observed destination |
| --- | --- |
| Log in | The app root resolves to a sign-in screen with draft invoices as its post-authentication destination. [App root](https://app.acctual.com/) · [Sign-in screen](https://app.acctual.com/sign-in?redirect_url=https://app.acctual.com/invoices/draft) |
| Sign up | The marketing link leads to Acctual's signup screen, which directs new signup to Altitude and provides a sign-in link for existing Acctual users. [Acctual signup](https://app.acctual.com/sign-up) · [Altitude signup](https://app.altitude.xyz/signup) |
| Guides | The current homepage links to Altitude support. The older Acctual Help Center also documents account setup and creating a first invoice. Those docs describe the legacy product flow. [Altitude Help Center](https://support.altitude.xyz/en/) · [Acctual account setup](https://help.acctual.com/en/articles/12849292-create-your-account) |

## Route inventory

[V] The published [sitemap](https://www.acctual.com/sitemap.xml) lists **89 routes**. A sitemap and link crawl found two additional requested URLs, `/altitude` and `/blog/crypto-to-fiat`. The `/about` redirect exposed the third additional route, `/free-invoice-software`. Across **92 known URLs**, the audit retrieved **87 distinct readable pages**, resolved **3 redirect aliases**, and confirmed **2 HTTP 404s**. The [robots file](https://www.acctual.com/robots.txt) points to the same sitemap. Counts exclude assets, query and fragment variants, and off-domain help and app pages.

A public HTTP crawl collected body text, link targets, and response metadata. The crawl deduplicated two redirect aliases, which were validated separately. Direct retrieval also checked the country-corridor routes missing from the web text index. Each readable sitemap URL was represented either by its retrieved page or by its redirect destination. This is coverage of the observed sitemap and link graph.

- The homepage's footer links the consulting-tax label to the recurring-invoice article. The corresponding consulting-tax article is available at its own URL. [Homepage](https://www.acctual.com/) · [Consulting tax article](https://www.acctual.com/blog/consulting-taxes-how-to-do-taxes-as-an-independent-contractor)
- The stablecoin comparison article links to an absent crypto-to-fiat article. The sitemap's fiat-to-crypto page loads at a different address. [Referring article](https://www.acctual.com/blog/usdc-vs-usdt-comparing-the-top-crypto-stablecoins) · [Linked 404](https://www.acctual.com/blog/crypto-to-fiat) · [Fiat-to-crypto article](https://www.acctual.com/blog/fiat-to-crypto)

### Standalone pages and indexes

| Route | Role or observed result |
| --- | --- |
| [`/`](https://www.acctual.com/) | Main conversion page |
| [`/404`](https://www.acctual.com/404) | Branded HTTP 404 |
| [`/about`](https://www.acctual.com/about) | Redirects to [free invoice software](https://www.acctual.com/free-invoice-software) |
| [`/agency-invoicing`](https://www.acctual.com/agency-invoicing) | Agency audience page |
| [`/altitude`](https://www.acctual.com/altitude) | Migration announcement and Altitude signup handoff. Discovered from navigation. |
| [`/blog`](https://www.acctual.com/blog) | Current article index |
| [`/blog-old`](https://www.acctual.com/blog-old) | Older article index with a separate route |
| [`/exporters`](https://www.acctual.com/exporters) | Exporter audience and cross-border invoicing |
| [`/free-invoice-software`](https://www.acctual.com/free-invoice-software) | Alternate conversion page. Discovered as the `/about` redirect destination. |
| [`/freelancer-invoicing`](https://www.acctual.com/freelancer-invoicing) | Freelancer audience page |
| [`/freshbooks-alternative`](https://www.acctual.com/freshbooks-alternative) | Competitor comparison |
| [`/invoice-templates`](https://www.acctual.com/invoice-templates) | Template downloads organized by file format |
| [`/old-home`](https://www.acctual.com/old-home) | Redirects to the [homepage](https://www.acctual.com/) |
| [`/pricing`](https://www.acctual.com/pricing) | Comparison table, benefit modules and FAQ |
| [`/privacy`](https://www.acctual.com/privacy) | Privacy policy |
| [`/stablecoin-invoicing`](https://www.acctual.com/stablecoin-invoicing) | General stablecoin invoice landing |
| [`/teams`](https://www.acctual.com/teams) | Redirects to [agency invoicing](https://www.acctual.com/agency-invoicing) |
| [`/terms`](https://www.acctual.com/terms) | Terms of service |
| [`/usdc-invoicing`](https://www.acctual.com/usdc-invoicing) | USDC invoice landing |
| [`/usdt-invoicing`](https://www.acctual.com/usdt-invoicing) | USDT invoice landing |

### Transfer-corridor pages

- [`australia-to-us`](https://www.acctual.com/locations/australia-to-us)
- [`canada-to-us`](https://www.acctual.com/locations/canada-to-us)
- [`germany-to-uk`](https://www.acctual.com/locations/germany-to-uk)
- [`germany-to-us`](https://www.acctual.com/locations/germany-to-us)
- [`hong-kong-to-us`](https://www.acctual.com/locations/hong-kong-to-us)
- [`japan-to-us`](https://www.acctual.com/locations/japan-to-us)
- [`singapore-to-us`](https://www.acctual.com/locations/singapore-to-us)
- [`uae-to-uk`](https://www.acctual.com/locations/uae-to-uk)
- [`uae-to-us`](https://www.acctual.com/locations/uae-to-us)
- [`uk-to-germany`](https://www.acctual.com/locations/uk-to-germany)
- [`uk-to-india`](https://www.acctual.com/locations/uk-to-india)
- [`uk-to-uae`](https://www.acctual.com/locations/uk-to-uae)
- [`uk-to-us`](https://www.acctual.com/locations/uk-to-us)
- [`us-to-australia`](https://www.acctual.com/locations/us-to-australia)
- [`us-to-canada`](https://www.acctual.com/locations/us-to-canada)
- [`us-to-germany`](https://www.acctual.com/locations/us-to-germany)
- [`us-to-hong-kong`](https://www.acctual.com/locations/us-to-hong-kong)
- [`us-to-japan`](https://www.acctual.com/locations/us-to-japan)
- [`us-to-singapore`](https://www.acctual.com/locations/us-to-singapore)
- [`us-to-uae`](https://www.acctual.com/locations/us-to-uae)
- [`us-to-uk`](https://www.acctual.com/locations/us-to-uk)

### Blog articles

- [`acctual-joins-altitude`](https://www.acctual.com/blog/acctual-joins-altitude)
- [`advantages-and-disadvantages-of-offshore-banking`](https://www.acctual.com/blog/advantages-and-disadvantages-of-offshore-banking)
- [`best-fiverr-alternatives-12-platforms-to-earn-more-in-2026`](https://www.acctual.com/blog/best-fiverr-alternatives-12-platforms-to-earn-more-in-2026)
- [`best-payment-options-for-freelancers`](https://www.acctual.com/blog/best-payment-options-for-freelancers)
- [`best-upwork-alternatives-12-platforms-to-find-better-work-in-2026`](https://www.acctual.com/blog/best-upwork-alternatives-12-platforms-to-find-better-work-in-2026)
- [`blockchain-billing`](https://www.acctual.com/blog/blockchain-billing)
- [`consulting-taxes-how-to-do-taxes-as-an-independent-contractor`](https://www.acctual.com/blog/consulting-taxes-how-to-do-taxes-as-an-independent-contractor)
- [`cross-border-b2b-payments`](https://www.acctual.com/blog/cross-border-b2b-payments)
- [`cross-border-payments-in-crypto-stablecoins-blockchain-solutions`](https://www.acctual.com/blog/cross-border-payments-in-crypto-stablecoins-blockchain-solutions)
- [`crypto-accounting`](https://www.acctual.com/blog/crypto-accounting)
- [`crypto-bookkeeping`](https://www.acctual.com/blog/crypto-bookkeeping)
- [`crypto-exchanges-vs-wallets-learn-the-difference`](https://www.acctual.com/blog/crypto-exchanges-vs-wallets-learn-the-difference)
- [`crypto-payment-processors`](https://www.acctual.com/blog/crypto-payment-processors)
- [`crypto-payroll-guide`](https://www.acctual.com/blog/crypto-payroll-guide)
- [`crypto-to-fiat`](https://www.acctual.com/blog/crypto-to-fiat) — Linked article URL returns HTTP 404
- [`crypto-treasury-management-track-and-secure-digital-assets`](https://www.acctual.com/blog/crypto-treasury-management-track-and-secure-digital-assets)
- [`fiat-to-crypto`](https://www.acctual.com/blog/fiat-to-crypto)
- [`freelance-writer-invoicing`](https://www.acctual.com/blog/freelance-writer-invoicing)
- [`freelancing-in-web3-the-best-crypto-job-platforms`](https://www.acctual.com/blog/freelancing-in-web3-the-best-crypto-job-platforms)
- [`get-paid-in-crypto`](https://www.acctual.com/blog/get-paid-in-crypto)
- [`get-paid-same-day`](https://www.acctual.com/blog/get-paid-same-day)
- [`get-paid-upwork-receive-stablecoins-crypto`](https://www.acctual.com/blog/get-paid-upwork-receive-stablecoins-crypto)
- [`graphic-design-invoice`](https://www.acctual.com/blog/graphic-design-invoice)
- [`how-to-accept-international-payments`](https://www.acctual.com/blog/how-to-accept-international-payments)
- [`how-to-pay-an-invoice`](https://www.acctual.com/blog/how-to-pay-an-invoice)
- [`how-to-receive-money-from-abroad`](https://www.acctual.com/blog/how-to-receive-money-from-abroad)
- [`how-to-send-usdc`](https://www.acctual.com/blog/how-to-send-usdc)
- [`how-to-send-usdt`](https://www.acctual.com/blog/how-to-send-usdt)
- [`how-to-set-up-recurring-invoices`](https://www.acctual.com/blog/how-to-set-up-recurring-invoices)
- [`how-to-transfer-usdc-to-a-bank-account`](https://www.acctual.com/blog/how-to-transfer-usdc-to-a-bank-account)
- [`how-to-transfer-usdt-to-a-bank-account`](https://www.acctual.com/blog/how-to-transfer-usdt-to-a-bank-account)
- [`influencer-invoicing-how-to-get-paid-on-time`](https://www.acctual.com/blog/influencer-invoicing-how-to-get-paid-on-time)
- [`introducing-acctual-ap-ar-for-both-fiat-and-digital-assets`](https://www.acctual.com/blog/introducing-acctual-ap-ar-for-both-fiat-and-digital-assets)
- [`past-due-vs-overdue-invoices`](https://www.acctual.com/blog/past-due-vs-overdue-invoices)
- [`paying-freelancers-overseas`](https://www.acctual.com/blog/paying-freelancers-overseas)
- [`paying-international-contractors`](https://www.acctual.com/blog/paying-international-contractors)
- [`payment-methods-for-international-trade`](https://www.acctual.com/blog/payment-methods-for-international-trade)
- [`payoneer-alternatives`](https://www.acctual.com/blog/payoneer-alternatives)
- [`paypal-invoice-fees-are-they-worth-it`](https://www.acctual.com/blog/paypal-invoice-fees-are-they-worth-it)
- [`revolut-alternatives`](https://www.acctual.com/blog/revolut-alternatives)
- [`stablecoin-directory`](https://www.acctual.com/blog/stablecoin-directory)
- [`stablecoin-tax-guide`](https://www.acctual.com/blog/stablecoin-tax-guide)
- [`transferring-large-sums-of-money-internationally`](https://www.acctual.com/blog/transferring-large-sums-of-money-internationally)
- [`usdc-vs-usdt-comparing-the-top-crypto-stablecoins`](https://www.acctual.com/blog/usdc-vs-usdt-comparing-the-top-crypto-stablecoins)
- [`video-film-production-invoices`](https://www.acctual.com/blog/video-film-production-invoices)
- [`web-design-development-invoice`](https://www.acctual.com/blog/web-design-development-invoice)
- [`what-is-contra-the-commission-free-freelance-platform-explained`](https://www.acctual.com/blog/what-is-contra-the-commission-free-freelance-platform-explained)
- [`what-is-otc-crypto`](https://www.acctual.com/blog/what-is-otc-crypto)
- [`what-s-the-difference-between-an-invoice-vs-a-statement`](https://www.acctual.com/blog/what-s-the-difference-between-an-invoice-vs-a-statement)
- [`why-do-bank-transfers-take-so-long`](https://www.acctual.com/blog/why-do-bank-transfers-take-so-long)
- [`wise-alternatives`](https://www.acctual.com/blog/wise-alternatives)
