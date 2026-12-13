import { expect, setSystemTime, test } from 'bun:test'
import { Database } from 'bun:sqlite'
import worker from './worker.mjs'

function database() {
  const sqlite = new Database(':memory:')
  for (const migration of ['0001_diagnostics', '0002_basin_exports']) {
    sqlite.exec(require('node:fs').readFileSync(new URL(`./migrations/${migration}.sql`, import.meta.url), 'utf8'))
  }
  return {
    prepare(sql) {
      return { bind: (...params) => () => sqlite.query(sql).all(...params) }
    },
    async batch(statements) {
      return sqlite.transaction(() => statements.map((statement) => ({ results: statement() })))()
    },
    close: () => sqlite.close(),
  }
}

test('analytics use closed daily windows and count a retried batch once', async () => {
  const db = database()
  const secret = 'isolated-diagnostics-worker-test-secret'
  const env = { DB: db, DIAGNOSTICS_SERVICE_SECRET: secret }
  const today = '2026-12-13'
  const cell = { surface: 'startup', outcome: 'success', count: 3 }
  const batch = () => ({ schemaVersion: 1, batchId: crypto.randomUUID(), day: today, release: 'preview', counters: [cell] })
  const send = (path, data, token = secret) => worker.fetch(new Request(`https://worker.invalid${path}`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify(data),
  }), env)
  try {
    setSystemTime(new Date('2026-12-13T12:00:00Z'))
    expect((await send('/batches', batch(), 'wrong-secret')).status).toBe(401)
    const first = batch()
    expect((await send('/batches', first)).status).toBe(202)
    expect((await send('/batches', first)).status).toBe(202)
    expect((await send('/batches', { ...first, counters: [{ ...cell, count: 4 }] })).status).toBe(409)
    for (let index = 1; index < 20; index++) expect((await send('/batches', batch())).status).toBe(202)
    const result = await send('/aggregates', { day: today })
    expect(result.status).toBe(400)
    setSystemTime(new Date('2026-12-14T00:01:00Z'))
    expect((await send('/batches', first)).status).toBe(202)
    const underThreshold = {
      schemaVersion: 1, batchId: crypto.randomUUID(), day: today, release: 'stable', counters: [cell],
    }
    expect((await send('/batches', underThreshold)).status).toBe(202)
    expect((await send('/batches', underThreshold)).status).toBe(202)
    const closed = await send('/aggregates', { day: today })
    expect(await closed.json()).toEqual({
      day: today, state: 'available',
      cells: [{ release: 'preview', ...cell, count: 60, batches: 20 }],
    })
    const exported = []
    const paidFixture = { ...env, BASIN_STREAM: { send: async (rows) => exported.push(...rows) } }
    await worker.scheduled({}, paidFixture)
    await worker.scheduled({}, paidFixture)
    expect(exported).toEqual([{
      id: 'v1:2026-12-13:preview:startup:success', day: today, release: 'preview',
      ...cell, count: 60, batches: 20,
    }])
    setSystemTime(new Date('2026-12-15T02:00:00Z'))
    const sparse = await send('/aggregates', { day: '2026-12-14' })
    expect(await sparse.json()).toEqual({ day: '2026-12-14', state: 'withheld', cells: [] })
    await worker.scheduled({}, env)
    expect((await send('/batches', first)).status).toBe(400)
  } finally {
    setSystemTime()
    db.close()
  }
})
