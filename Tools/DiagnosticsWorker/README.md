# Tallylane diagnostic aggregation

The NestJS API validates anonymous input before forwarding only the approved body to the Worker. The Worker checks the input again and atomically records the retry receipt, write budget and daily cells in an isolated D1 database. The report contains only closed daily cells with at least 20 accepted contributing batches. Counts describe diagnostic submissions and events. They cannot estimate how many individual people or devices submitted them.

## Local checks

Build the workspace contracts, then run `bun test` from this directory. The test exercises the Worker entrypoint, real SQLite statements, receipt replay, aggregation and export through a fixture binding. It does not run Cloudflare's hosted D1 or Basin service.

## Free staging

Use an approved Cloudflare account and a dedicated free-stage D1 database. Set `TALLYLANE_DIAGNOSTICS_D1_ID` for `cloudflare.config.ts`, apply the checked-in D1 migrations to that database, and set the `DIAGNOSTICS_SERVICE_SECRET` binding as a secret. Point the API `DIAGNOSTICS_WORKER_URL` and matching service secret at that test Worker. Verify generated configuration, hosted D1 batch behavior, private service access, log exclusions and quota limits before depending on this topology. The local budget allows at most 1,500 successful batches per UTC day. Recheck effective database reads and writes on the actual service before enabling wider collection.

The first deployment is for explicitly authorized synthetic input. The existing iOS local diagnostic setting has separate consent. This Worker never needs App account or staff session credentials.

## Warehouse adapter

The included free-stage configuration has no Basin binding. With approved paid infrastructure, attach the optional `BASIN_STREAM` binding to an isolated aggregate stream. Configure the sink with only the exported fields and an Iceberg table in a dedicated catalog. Each closed cell has a deterministic ID. Use that ID in query deduplication, including after a crash between stream receipt and local export checkpoint. The fixed SQL in this directory illustrates a daily query. Confirm the parameter binding and result type against the selected Basin SQL interface before exposing warehouse reads to Admin. Configure and verify row, snapshot and orphan-file expiry to enforce the 90-day cap before sending data.

[Cloudflare D1 batch semantics](https://developers.cloudflare.com/d1/worker-api/d1-database/#batch) · [Basin stream binding](https://developers.cloudflare.com/basin-pipelines/streams/writing-to-streams/) · [Basin snapshot cleanup](https://developers.cloudflare.com/basin-catalog/table-maintenance/)
