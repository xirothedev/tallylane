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