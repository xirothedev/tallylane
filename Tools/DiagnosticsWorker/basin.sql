-- Query closed aggregate rows only. Retries reuse the same ID and values.
SELECT id, day, release, surface, outcome, MAX(count) AS count, MAX(batches) AS batches
FROM diagnostics.daily_cells
WHERE day = $1 AND batches >= 20
GROUP BY id, day, release, surface, outcome
ORDER BY release, surface, outcome;
