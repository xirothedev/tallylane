# Public landing page best-practice checklist

The web starter lives in [apps/web](../../apps/web/README.md). The [landing implementation plan](../plans/web-landing.md) covers the first review build. This checklist governs public launch.

- Verify the production domain, publishing entity, site ownership, HTTPS, and redirect behavior. Keep staging private or excluded from indexing. Keep deployment and rollback reproducible.
- Lead with a concise Vietnamese explanation of what Tallylane does and who it serves. Supply an English version where maintained. State actual platform and device requirements. Show current screenshots with synthetic data and accessible descriptive text. Document only released features or clearly labeled prerelease information.
- Use a working store link once the public listing exists. Verify region and product destination. Before launch, show an accurate availability status. Confirm separately whether any waitlist or email collection is needed before adding it.
- Publish stable Privacy, Terms, and Support URLs with the correct ownership and contact details. Align site and App Store claims about data handling, account deletion when available, sync, bank support, AI, and device requirements with the shipping build. Test the support contact path and link it from the app and listing. The App Review plan records the shared legal MDX layout and browser behavior. [Legal documents implementation plan](../plans/app-store-review.md#legal-documents-on-the-landing-site) · [Apple's App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- Check mobile layout, zoom, keyboard traversal, headings, readable type and contrast, Reduced Motion and screen-reader use. Set a performance budget, use optimized images, and verify low-bandwidth rendering with JavaScript disabled where feasible.
- Set metadata for search and link previews, canonical URLs, language alternates, a sitemap and robots rules for published content. Verify as published and test real 404 and offline behavior.
- Treat analytics, tracking, cookies, embedded third-party tools, and forms as separately approved additions. Define data collected, consent, retained logs, security, retention and deletion before adding them. Keep the public site independent of Admin sign-in and financial systems.
- Before launch, verify App Store, Privacy and Support links, contract/status claims, accessibility, URL routing, deployment credentials, and a rollback with someone responsible for updates and support.

## Public release data

Load or bundle [release-data.v1.json](release-data.v1.json) and validate it against [release-data.schema.v1.json](release-data.schema.v1.json) at build time. The dataset starts with unverified release availability and empty platform and feature lists. Render an unavailable or unconfirmed state for fields without verified values. Keep the Vietnamese and English display copy in the landing's localization layer. Use stable feature IDs and verified platform requirement records to drive that copy.

| Data | Evidence to record |
| --- | --- |
| Public availability, release version and store URL | Check the public store listing for the correct product, region and version. Save the source URL and verification date. |
| Platform, minimum OS and supported device families | Verify the release requirements against the shipping build and the published listing or release notes. |
| Feature availability | Verify each feature against the published build and corresponding release evidence. Use the prerelease status only when there is evidence approved for publication. |

Review changes before publishing. Keep the provenance with each populated record and confirm its public source, content, URL and date. Keep downloads, user counts and uptime absent until an authoritative source and a publication decision exist. The landing can render the committed bundle without contacting the Tallylane API.
