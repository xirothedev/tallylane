import {
  diagnosticsBatchSchema,
  diagnosticsQuerySchema,
} from '../../packages/contracts/dist/index.js'
import { exportClosedDiagnostics } from './basin.mjs'

const dayMillis = 86_400_000
const maxDailyBatches = 1_500
const maxBody = 8 * 1024
const isoDay = (ms) => new Date(ms).toISOString().slice(0, 10)
const ok = (data, status = 200) => Response.json(data, {
  status,
  headers: { 'Cache-Control': 'no-store' },
})
const fail = (status) => ok({ accepted: false }, status)

async function digest(value) {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return Array.from(new Uint8Array(hash), (byte) => byte.toString(16).padStart(2, '0')).join('')
}

async function boundedJson(request) {
  const body = request.body?.getReader()
  if (!body) return fail(400)
  const bytes = new Uint8Array(maxBody)
  let length = 0
  try {
    for (;;) {
      const { value, done } = await body.read()
      if (done) break
      if (length + value.length > maxBody) {
        await body.cancel().catch(() => undefined)
        return fail(413)
      }
      bytes.set(value, length)
      length += value.length
    }
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(0, length)))
  } catch {
    return fail(400)
  } finally {
    body.releaseLock()
  }
}

async function ingest(db, input, now) {
  const parsed = diagnosticsBatchSchema.safeParse(input)
  if (!parsed.success) return fail(400)
  const { batchId, counters, day, release } = parsed.data
  const today = isoDay(now)
  const fresh = day === today || day === isoDay(now - 5 * 60_000)
  if (day < isoDay(now - dayMillis) || day > today) return fail(400)
  const key = await digest(batchId)
  const fingerprint = await digest(JSON.stringify([
    day, release,
    counters.map(({ surface, outcome, count }) => [surface, outcome, count])
      .sort((left, right) => String(left).localeCompare(String(right))),
  ]))
  const attempt = crypto.randomUUID()
  const accepted = 'EXISTS (SELECT 1 FROM receipts WHERE id = ? AND attempt = ?)'
  const results = await db.batch([
    db.prepare(`
      INSERT INTO receipts (id, digest, attempt, expires)
      SELECT ?, ?, ?, ? WHERE ? = 1
        AND COALESCE((SELECT batches FROM daily_budget WHERE day = ?), 0) < ?
      ON CONFLICT (id) DO NOTHING
    `).bind(key, fingerprint, attempt, now + dayMillis, Number(fresh), today, maxDailyBatches),
    db.prepare(`
      INSERT INTO daily_budget (day, batches) SELECT ?, 1 WHERE ${accepted}
      ON CONFLICT (day) DO UPDATE SET batches = batches + 1
    `).bind(today, key, attempt),
    ...counters.map(({ surface, outcome, count }) => db.prepare(`
      INSERT INTO daily_cells (day, release, surface, outcome, count, batches)
      SELECT ?, ?, ?, ?, ?, 1 WHERE ${accepted}
      ON CONFLICT (day, release, surface, outcome)
      DO UPDATE SET count = count + excluded.count, batches = batches + 1
    `).bind(today, release, surface, outcome, count, key, attempt)),
    db.prepare('SELECT digest FROM receipts WHERE id = ? AND expires > ?').bind(key, now),
  ])
  const existing = results.at(-1).results[0]
  if (!existing) return fail(fresh ? 429 : 400)
  return existing.digest === fingerprint ? ok({ accepted: true }, 202) : fail(409)
}

async function report(db, input, now) {
  const parsed = diagnosticsQuerySchema.safeParse(input)
  if (!parsed.success) return fail(400)
  const { day } = parsed.data
  if (day >= isoDay(now) || day < isoDay(now - 30 * dayMillis)) return fail(400)
  const [visible, any] = await db.batch([
    db.prepare(`
      SELECT release, surface, outcome, count, batches FROM daily_cells
      WHERE day = ? AND batches >= 20
      ORDER BY release, surface, outcome
    `).bind(day),
    db.prepare('SELECT 1 FROM daily_cells WHERE day = ? LIMIT 1').bind(day),
  ])
  const cells = visible.results
  return ok({ day, state: cells.length ? 'available' : any.results.length ? 'withheld' : 'empty', cells })
}

export default {
  async fetch(request, env) {
    const header = request.headers.get('Authorization')
    if (!env.DIAGNOSTICS_SERVICE_SECRET || env.DIAGNOSTICS_SERVICE_SECRET.length < 32 ||
        !header || await digest(header) !== await digest(`Bearer ${env.DIAGNOSTICS_SERVICE_SECRET}`)) {
      return fail(401)
    }
    const url = new URL(request.url)
    if (request.method !== 'POST' || url.search || !['/batches', '/aggregates'].includes(url.pathname)) return fail(404)
    const input = await boundedJson(request)
    if (input instanceof Response) return input
    try {
      return await (url.pathname === '/batches' ? ingest : report)(env.DB, input, Date.now())
    } catch {
      return fail(503)
    }
  },
  async scheduled(_event, env) {
    const results = await Promise.allSettled([
      runDiagnosticsMaintenance(env),
      runApiMaintenance(env),
    ])
    if (results[0].status === 'rejected') throw new Error('Diagnostic maintenance failed')
    if (results[1].status === 'rejected') throw new Error('API maintenance invocation failed')
  },
}

async function runDiagnosticsMaintenance(env) {
  const now = Date.now()
  const cutoff = isoDay(now - 30 * dayMillis)
  await env.DB.batch([
    env.DB.prepare('DELETE FROM receipts WHERE id IN (SELECT id FROM receipts WHERE expires <= ? ORDER BY expires LIMIT 2000)').bind(now),
    env.DB.prepare('DELETE FROM daily_budget WHERE day < ?').bind(cutoff),
    env.DB.prepare('DELETE FROM daily_cells WHERE day < ?').bind(cutoff),
    env.DB.prepare('DELETE FROM basin_exports WHERE day < ?').bind(cutoff),
  ])
  if (env.BASIN_STREAM) await exportClosedDiagnostics(env.DB, env.BASIN_STREAM, isoDay(now), cutoff)
}

async function runApiMaintenance(env) {
  if (!env.MAINTENANCE_API_ORIGIN || !env.MAINTENANCE_SERVICE_SECRET) return
  const origin = new URL(env.MAINTENANCE_API_ORIGIN)
  if (origin.protocol !== 'https:' || origin.username || origin.password) throw new Error('Invalid maintenance origin')
  const response = await fetch(new URL('/internal/maintenance', origin), {
    method: 'POST',
    headers: { authorization: `Bearer ${env.MAINTENANCE_SERVICE_SECRET}`, 'content-type': 'application/json' },
    body: '{}',
    redirect: 'error',
    signal: AbortSignal.timeout(5_000),
  })
  if (response.status !== 204) throw new Error('Maintenance invocation failed')
}
