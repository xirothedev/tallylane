export async function exportClosedDiagnostics(db, stream, today, cutoff) {
  const [pending] = await db.batch([
    db.prepare(`
      SELECT DISTINCT c.day FROM daily_cells c
      WHERE c.day >= ? AND c.day < ? AND c.batches >= 20
        AND NOT EXISTS (SELECT 1 FROM basin_exports e WHERE e.day = c.day)
      ORDER BY c.day LIMIT 1
    `).bind(cutoff, today),
  ])
  const day = pending.results[0]?.day
  if (!day) return
  const [closed] = await db.batch([
    db.prepare(`
      SELECT release, surface, outcome, count, batches FROM daily_cells
      WHERE day = ? AND batches >= 20 ORDER BY release, surface, outcome
    `).bind(day),
  ])
  if (!closed.results.length) return
  await stream.send(closed.results.map((cell) => ({
    id: `v1:${day}:${cell.release}:${cell.surface}:${cell.outcome}`,
    day,
    ...cell,
  })))
  await db.batch([db.prepare('INSERT INTO basin_exports VALUES (?) ON CONFLICT DO NOTHING').bind(day)])
}
