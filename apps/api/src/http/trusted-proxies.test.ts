import { describe, expect, it } from "vitest";
import { createApi } from "../bootstrap.js";
import { parseTrustedProxies } from "./trusted-proxies.js";

describe("parseTrustedProxies", () => {
  it("trusts nothing by default and reads addresses, ranges and names", () => {
    expect(parseTrustedProxies("")).toEqual([]);
    expect(parseTrustedProxies("loopback, 10.0.0.0/8,192.0.2.1,2001:db8::/32,::1")).toEqual([
      "loopback",
      "10.0.0.0/8",
      "192.0.2.1",
      "2001:db8::/32",
      "::1",
    ]);
  });

  it.each([
    "true",
    "1",
    "*",
    "0.0.0.0/0",
    "0.0.0.0/1",
    "10.0.0.0/33",
    "::/0",
    "::/16",
    "::ffff:0:0/96",
    "0:0:1::/16",
    "proxy.example",
    "10.0.0.0/8/8",
  ])("rejects %s", (value) => {
    expect(() => parseTrustedProxies(value)).toThrow("TRUSTED_PROXIES");
  });
});

describe("client address behind a proxy", () => {
  const database = "postgresql://synthetic:synthetic@127.0.0.1:1/tallylane_test";
  const local = {
    API_ENV: "test",
    DATABASE_URL: database,
    SYNTHETIC_PROOF_SECRET: "synthetic-probe-secret-not-used-outside-tests",
  };
  const onVercel = {
    VERCEL_ENV: "preview",
    DATABASE_URL: database,
    API_PUBLIC_URL: "https://api.example.invalid",
  };

  async function remaining(
    environment: NodeJS.ProcessEnv,
    forwarded: string[],
    header = "X-Forwarded-For",
  ) {
    const app = await createApi(environment);
    try {
      await app.listen(0, "127.0.0.1");
      const url = new URL("/v1/auth/challenges", await app.getUrl());
      const left: number[] = [];
      for (const address of forwarded) {
        const response = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json", [header]: address },
          body: "{}",
        });
        await response.body?.cancel();
        left.push(Number(response.headers.get("x-ratelimit-remaining")));
      }
      return left;
    } finally {
      await app.close();
    }
  }

  it("ignores a forwarded address unless the proxy is trusted", async () => {
    expect(await remaining(local, ["192.0.2.1", "192.0.2.2"])).toEqual([29, 28]);
  });

  it("ignores Vercel's header when not running on Vercel", async () => {
    expect(await remaining(local, ["192.0.2.1", "192.0.2.2"], "X-Vercel-Forwarded-For")).toEqual([
      29, 28,
    ]);
  });

  it("limits each client separately on Vercel without any proxy setting", async () => {
    expect(
      await remaining(onVercel, ["192.0.2.1", "192.0.2.2", "192.0.2.1"], "X-Vercel-Forwarded-For"),
    ).toEqual([29, 29, 28]);
  });

  it("limits each client separately and ignores addresses the client prepends", async () => {
    expect(
      await remaining({ ...local, TRUSTED_PROXIES: "loopback" }, [
        "192.0.2.1",
        "192.0.2.2",
        "198.51.100.9, 192.0.2.1",
      ]),
    ).toEqual([29, 29, 28]);
  });
});
