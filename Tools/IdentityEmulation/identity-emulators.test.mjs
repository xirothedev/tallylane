import assert from 'node:assert/strict'
import test from 'node:test'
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
      assert.equal(localUrl.protocol, 'http:')
      assert.ok(['localhost', '127.0.0.1'].includes(localUrl.hostname))
      assert.ok(localUrl.port)
      // The emulator advertises localhost but binds IPv4 loopback. Avoid DNS
      // ambiguity and never follow a redirect to a nonlocal service.
      const origin = `http://127.0.0.1:${localUrl.port}`
      const metadataResponse = await fetch(`${origin}/.well-known/openid-configuration`, {
        redirect: 'error',
      })
      assert.equal(metadataResponse.status, 200)
      const metadata = await metadataResponse.json()
      assert.equal(typeof metadata.issuer, 'string')
      assert.equal(typeof metadata.authorization_endpoint, 'string')
      assert.equal(typeof metadata.token_endpoint, 'string')
      const keysResponse = await fetch(`${origin}${keysPath}`, { redirect: 'error' })
      assert.equal(keysResponse.status, 200)
      const keys = await keysResponse.json()
      assert.ok(Array.isArray(keys.keys) && keys.keys.length > 0)
    } finally {
      await emulator.close()
    }
  })
}
