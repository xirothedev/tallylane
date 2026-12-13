# Isolate diagnostic aggregation in Cloudflare

The diagnostics API needs durable retry handling and exact counts for suppression. Use a separate Cloudflare Worker and D1 database for anonymous deduplication and daily aggregation. Export only closed aggregate windows through Basin Pipelines to Basin Catalog on R2, and query them through Basin SQL. Keep identity, staff, audit and hosted ciphertext out of the warehouse. Analytics Engine may report pipeline health, while exact batch counts govern privacy thresholds.

The initial stage has a USD 0 infrastructure budget. D1 serves up to 30 days of reports within the free quota. Build and test the Basin adapter with local fixtures. Enable the hosted warehouse after approval of paid infrastructure once user adoption is stable. This keeps repeatable testing and useful short-term reports available before paying for managed warehousing. The warehouse cap is 90 days, including queryable snapshots.

[Diagnostics policy](0014-aggregate-diagnostic-telemetry.md) · [Delivery plan](../plans/nestjs-api.md#milestone-6--cloudflare-aggregate-diagnostics)
