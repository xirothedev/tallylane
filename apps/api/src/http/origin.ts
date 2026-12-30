const LOOPBACK_HOSTS = ["127.0.0.1", "localhost", "[::1]"];

export function isLoopbackHostname(hostname: string): boolean {
  return LOOPBACK_HOSTS.includes(hostname);
}

export function isOriginUrl(url: URL): boolean {
  return !url.username && !url.password && !url.search && !url.hash && url.pathname === "/";
}
