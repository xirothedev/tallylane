import { expect, test } from 'bun:test'
import { createEmulator } from 'emulate'

// These identities and client details are fixtures, not credentials.
const seed = {
  apple: {
    users: [{ email: 'identity-probe@example.com', name: 'Synthetic User' }],
    oauth_clients: [{
      client_id: 'dev.example.synthetic',
      team_id: 'SYNTHETIC0',
      name: 'Synthetic Apple Client',
      redirect_uris: ['http://localhost:3000/callback/apple'],
    }],
  },
  google: {
    users: [{ email: 'identity-probe@example.com', name: 'Synthetic User' }],
    oauth_clients: [{
      client_id: 'synthetic-client',
      client_secret: 'synthetic-only-not-a-secret',
      redirect_uris: ['http://localhost:3000/callback/google'],
    }],
  },
}

for (const [service, keysPath] of [
  ['apple', '/auth/keys'],
  ['google', '/oauth2/v3/certs'],
]) {
  test(`${service} emulator exposes local OIDC metadata and signing keys`, async () => {
    const emulator = await createEmulator({ service, port: 0, hostname: '127.0.0.1', seed })
    try {
      const localUrl = new URL(emulator.url)
      expect(localUrl.protocol).toBe('http:')
      expect(['localhost', '127.0.0.1']).toContain(localUrl.hostname)
      expect(localUrl.port).toBeTruthy()
      // The emulator advertises localhost but binds IPv4 loopback. Avoid DNS
      // ambiguity and never follow a redirect to a nonlocal service.
      const origin = `http://127.0.0.1:${localUrl.port}`
      const metadataResponse = await fetch(`${origin}/.well-known/openid-configuration`, {
        redirect: 'error',
      })
      expect(metadataResponse.status).toBe(200)
      const metadata = await metadataResponse.json()
      expect(typeof metadata.issuer).toBe('string')
      expect(typeof metadata.authorization_endpoint).toBe('string')
      expect(typeof metadata.token_endpoint).toBe('string')
      const keysResponse = await fetch(`${origin}${keysPath}`, { redirect: 'error' })
      expect(keysResponse.status).toBe(200)
      const keys = await keysResponse.json()
      expect(Array.isArray(keys.keys)).toBe(true)
      expect(keys.keys.length).toBeGreaterThan(0)
    } finally {
      await emulator.close()
    }
  })
}
test.skipIf(!process.env.TEST_DATABASE_URL)('Apple emulator completes a Tallylane registration and provider revocation', async () => {
  const { createApi } = await import('../../apps/api/dist/bootstrap.js')
  const emulator = await createEmulator({ service: 'apple', port: 0, hostname: '127.0.0.1', seed })
  const advertised = new URL(emulator.url)
  const origin = `http://127.0.0.1:${advertised.port}`
  const clientId = seed.apple.oauth_clients[0].client_id
  const redirectUri = seed.apple.oauth_clients[0].redirect_uris[0]
  let api
  try {
    const discovery = await fetch(`${origin}/.well-known/openid-configuration`, { redirect: 'error' })
    const { issuer } = await discovery.json()
    api = await createApi({
      API_ENV: 'test',
      DATABASE_URL: process.env.TEST_DATABASE_URL,
      APPLE_EMULATOR_CLIENT_ID: clientId,
      APPLE_EMULATOR_ISSUER: issuer,
      APPLE_EMULATOR_JWKS_URL: `${origin}/auth/keys`,
    })
    await api.listen(0, '127.0.0.1')
    const base = await api.getUrl()
    const postApi = (path, body) => fetch(new URL(path, base), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    })
    const prepared = await postApi('/v1/auth/challenges', { provider: 'apple', intent: 'register' })
    expect(prepared.status).toBe(201)
    const { challengeId, nonce } = await prepared.json()
    const callback = await fetch(`${origin}/auth/authorize/callback`, {
      method: 'POST',
      body: new URLSearchParams({
        email: seed.apple.users[0].email,
        client_id: clientId,
        redirect_uri: redirectUri,
        scope: 'openid',
        nonce,
      }),
      redirect: 'manual',
    })
    expect(callback.status).toBe(302)
    const code = new URL(callback.headers.get('location')).searchParams.get('code')
    const tokens = await fetch(`${origin}/auth/token`, {
      method: 'POST',
      body: new URLSearchParams({ grant_type: 'authorization_code', code, client_id: clientId, redirect_uri: redirectUri }),
      redirect: 'error',
    })
    expect(tokens.status).toBe(200)
    const { id_token: proof, refresh_token: refreshToken } = await tokens.json()
    const exchange = await postApi('/v1/auth/exchange', { challengeId, proof })
    expect(exchange.status).toBe(200)
    const session = await exchange.json()
    const profile = await fetch(new URL('/v1/me', base), {
      headers: { authorization: `Bearer ${session.accessToken}` },
    })
    expect(profile.status).toBe(200)
    expect((await profile.json()).signInMethods[0]).toMatchObject({ provider: 'apple', original: true })
    expect((await postApi('/v1/auth/exchange', { challengeId, proof })).status).toBe(401)
    const revoked = await fetch(`${origin}/auth/revoke`, {
      method: 'POST',
      body: new URLSearchParams({ token: refreshToken, client_id: clientId }),
      redirect: 'error',
    })
    expect(revoked.status).toBe(200)
    const refresh = await fetch(`${origin}/auth/token`, {
      method: 'POST',
      body: new URLSearchParams({ grant_type: 'refresh_token', refresh_token: refreshToken, client_id: clientId }),
      redirect: 'error',
    })
    expect(refresh.status).toBe(400)
  } finally {
    await api?.close()
    await emulator.close()
  }
})

test.skipIf(!process.env.TEST_DATABASE_URL)('two clients use encrypted versions, recover a key, and respect a tombstone', async () => {
  const { createApi } = await import('../../apps/api/dist/bootstrap.js')
  const { SignJWT } = await import('../../apps/api/node_modules/jose/dist/webapi/index.js')
  const bucket = 'tallylane-fixture-ciphertext'
  const emulator = await createEmulator({
    service: 'aws', port: 0, hostname: '127.0.0.1',
    seed: { aws: { s3: { buckets: [{ name: bucket }] } } },
  })
  const endpoint = `http://127.0.0.1:${new URL(emulator.url).port}`
  const objectStore = new Bun.S3Client({
    endpoint, bucket, region: 'us-east-1',
    accessKeyId: 'fixture-access', secretAccessKey: 'fixture-secret',
  })
  const proofSecret = 'synthetic-encrypted-storage-fixture-key'
  let api
  let clockDelta = 0
  try {
    api = await createApi({
      API_ENV: 'test', DATABASE_URL: process.env.TEST_DATABASE_URL, SYNTHETIC_PROOF_SECRET: proofSecret,
      SYNC_S3_ENDPOINT: endpoint, SYNC_S3_BUCKET: bucket,
      SYNC_S3_ACCESS_KEY: 'fixture-access', SYNC_S3_SECRET_KEY: 'fixture-secret',
    }, () => new Date(Date.now() + clockDelta))
    await api.listen(0, '127.0.0.1')
    const base = await api.getUrl()
    const request = (path, token, method = 'GET', body, headers = {}) => fetch(new URL(path, base), {
      method, body, headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
    })
    const json = (path, token, body) => request(path, token, 'POST', JSON.stringify(body), {
      'content-type': 'application/json',
    })
    const subject = crypto.randomUUID()
    const proof = (nonce, intent, sub) => new SignJWT({ nonce, intent })
      .setProtectedHeader({ alg: 'HS256' })
      .setIssuer('urn:tallylane:synthetic:google').setAudience('tallylane-api:local')
      .setSubject(sub).setIssuedAt().setExpirationTime('2m').sign(new TextEncoder().encode(proofSecret))
    async function signIn(intent, sub) {
      const response = await json('/v1/auth/challenges', undefined, { provider: 'google', intent })
      const { challengeId, nonce } = await response.json()
      const exchanged = await json('/v1/auth/exchange', undefined, { challengeId, proof: await proof(nonce, intent, sub) })
      expect(exchanged.status).toBe(200)
      return (await exchanged.json()).accessToken
    }
    const first = await signIn('register', subject)
    const second = await signIn('sign_in', subject)
    const outsider = await signIn('register', crypto.randomUUID())
    expect(await (await request('/v1/me/sync', first)).json()).toEqual({ enabled: false, revision: 0 })
    expect((await json('/v1/me/sync', first, { approved: true })).status).toBe(200)
    const recoveryKey = crypto.getRandomValues(new Uint8Array(32))
    const key = await crypto.subtle.importKey('raw', recoveryKey, 'AES-GCM', false, ['encrypt'])
    const nonce = crypto.getRandomValues(new Uint8Array(12))
    const plaintext = new TextEncoder().encode('synthetic transaction')
    const ciphertext = await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce }, key, plaintext)
    const recovered = await crypto.subtle.importKey('raw', recoveryKey, 'AES-GCM', false, ['decrypt'])
    const record = `/v1/me/sync/records/transactions/${crypto.randomUUID()}`
    const commandKey = crypto.randomUUID()
    const upload = (token, idempotencyKey) => request(record, token, 'PUT', ciphertext, {
      'content-type': 'application/octet-stream', 'idempotency-key': idempotencyKey, 'x-base-revision': '0',
    })
    const created = await upload(first, commandKey)
    expect(created.status).toBe(200)
    const version = await created.json()
    expect(version).toMatchObject({ state: 'current', revision: 1 })
    expect(await (await upload(first, commandKey)).json()).toEqual(version)
    const conflict = await upload(second, crypto.randomUUID())
    const candidate = await conflict.json()
    expect(candidate).toMatchObject({ state: 'conflict', revision: 2 })
    const resolved = await request(record, first, 'PUT', ciphertext, {
      'content-type': 'application/octet-stream', 'idempotency-key': crypto.randomUUID(),
      'x-base-revision': '1', 'x-resolve-conflict': candidate.id,
    })
    expect(resolved.status).toBe(200)
    expect(await resolved.json()).toMatchObject({ state: 'current', revision: 3, resolves: candidate.id })
    const versionPath = `/v1/me/sync/versions/${version.id}`
    expect((await request(versionPath, outsider)).status).toBe(404)
    const download = await request(versionPath, second)
    expect(download.status).toBe(200)
    const bytes = await download.arrayBuffer()
    expect(new TextDecoder().decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, recovered, bytes))).toBe('synthetic transaction')
    const wrong = await crypto.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['decrypt'])
    await expect(crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, wrong, bytes)).rejects.toThrow()
    expect((await request(record, first, 'DELETE')).status).toBe(204)
    expect((await upload(second, crypto.randomUUID())).status).toBe(409)
    expect((await request(versionPath, second)).status).toBe(404)
    const feed = await request('/v1/me/sync/changes?after=0', second)
    expect((await feed.json()).items.map(({ state }) => state)).toEqual(['current', 'conflict', 'current', 'deleted'])
    expect((await objectStore.list()).contents ?? []).toHaveLength(0)

    clockDelta = -60_000
    const stale = await request(`/v1/me/sync/records/spending_accounts/${crypto.randomUUID()}`, first, 'PUT',
      ciphertext, {
        'content-type': 'application/octet-stream',
        'idempotency-key': crypto.randomUUID(),
        'x-base-revision': '0',
      })
    expect(stale.status).toBe(409)
    expect((await objectStore.list()).contents ?? []).toHaveLength(0)
    clockDelta = 0

    const retained = await request(`/v1/me/sync/records/spending_accounts/${crypto.randomUUID()}`, first, 'PUT',
      ciphertext, {
        'content-type': 'application/octet-stream',
        'idempotency-key': crypto.randomUUID(),
        'x-base-revision': '0',
      })
    expect(retained.status).toBe(200)
    const retainedVersion = await retained.json()
    expect((await objectStore.list()).contents).toHaveLength(1)
    const prepared = await json('/v1/me/deletion-requests', first, {})
    expect(prepared.status).toBe(201)
    const { id, receipt } = await prepared.json()
    const confirmation = await json('/v1/me/auth/challenges', first, {
      intent: 'deletion_confirm', provider: 'google', targetId: id,
    })
    const { challengeId, nonce: approvalNonce } = await confirmation.json()
    const deleted = await json(`/v1/me/deletion-requests/${id}/confirm`, first, {
      challengeId, approved: true, proof: await proof(approvalNonce, 'deletion_confirm', subject),
    })
    expect(deleted.status).toBe(202)
    expect((await request(`/v1/me/sync/versions/${retainedVersion.id}`, second)).status).toBe(401)
    let state
    const deadline = Date.now() + 3_000
    do {
      const status = await request(`/v1/deletion-requests/${id}`, receipt)
      state = (await status.json()).status
      if (state === 'completed') break
      await Bun.sleep(50)
    } while (Date.now() < deadline)
    expect(state).toBe('completed')
    expect((await objectStore.list()).contents ?? []).toHaveLength(0)
  } finally {
    await api?.close()
    await emulator.close()
  }
})
