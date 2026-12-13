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
