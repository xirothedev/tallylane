import { isIP } from "node:net";

const NAMED_RANGES = ["loopback", "linklocal", "uniquelocal"];

/** A range wide enough to include arbitrary clients would let them choose their own address. */
function isNarrowRange(entry: string): boolean {
  if (NAMED_RANGES.includes(entry)) return true;
  const [address = "", prefix, ...rest] = entry.split("/");
  const version = isIP(address);
  if (!version || address.includes("%") || rest.length > 0) return false;
  if (prefix === undefined) return true;
  if (!/^[1-9][0-9]{0,2}$/.test(prefix)) return false;
  const bits = Number(prefix);
  if (version === 4) return bits >= 8 && bits <= 32;
  // A subnet under 0::/16 can contain ::ffff:0:0/96, which is all of IPv4.
  const firstGroup = new URL(`http://[${address}]`).hostname.slice(1).split(":", 1)[0];
  return bits >= 16 && bits <= 128 && firstGroup !== "" && firstGroup !== "0";
}

/** Reads a comma-separated list of proxy addresses and CIDR ranges; empty trusts none. */
export function parseTrustedProxies(value: string): string[] {
  const entries = value
    .split(",")
    .map((entry) => entry.trim())
    .filter(Boolean);
  if (!entries.every(isNarrowRange)) {
    throw new Error("TRUSTED_PROXIES must list proxy addresses or narrow CIDR ranges");
  }
  return entries;
}
