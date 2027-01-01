import { spawn } from "node:child_process";
import { once } from "node:events";
import { request } from "node:http";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { expect } from "vitest";

export async function verifyCompiledRuntime(
  DATABASE_URL: string,
  SYNTHETIC_PROOF_SECRET: string,
  SYNTHETIC_STAFF_PROOF_SECRET: string,
  lifecycle: (base: string, excludeFromLogs: (...values: string[]) => void) => Promise<void>,
) {
  const child = spawn(
    process.execPath,
    [fileURLToPath(new URL("../dist/main.js", import.meta.url))],
    {
      env: {
        NODE_ENV: "test",
        API_ENV: "test",
        PORT: "0",
        DATABASE_URL,
        SYNTHETIC_PROOF_SECRET,
        SYNTHETIC_STAFF_PROOF_SECRET,
      },
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  const exited = once(child, "exit");
  const lines = createInterface({ input: child.stdout });
  let logs = "";
  child.stdout.on("data", (chunk) => {
    logs += String(chunk);
  });
  child.stderr.on("data", (chunk) => {
    logs += String(chunk);
  });
  const startupTimeout = AbortSignal.timeout(5_000);
  try {
    const listening = await Promise.race([
      once(lines, "line", { signal: startupTimeout }).then(
        ([line]) =>
          JSON.parse(String(line)) as {
            event: string;
            port: number;
          },
      ),
      exited.then(() => {
        throw new Error("Compiled API exited before opening its listener");
      }),
    ]);
    expect(listening.event).toBe("api_listening");
    const base = `http://127.0.0.1:${listening.port}`;
    const health = await fetch(new URL("/health", base), { signal: startupTimeout });
    expect(await health.json()).toEqual({ status: "ok", service: "tallylane-api" });
    expect((await fetch(new URL("/ready", base), { signal: startupTimeout })).status).toBe(200);
    const excluded = [SYNTHETIC_PROOF_SECRET, SYNTHETIC_STAFF_PROOF_SECRET, DATABASE_URL];
    await lifecycle(base, (...values) => {
      excluded.push(...values);
    });
    const secretLikeValue = "synthetic-request-value-must-stay-out-of-logs";
    const invalid = await fetch(new URL("/v1/auth/challenges", base), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ unexpected: secretLikeValue }),
      signal: AbortSignal.timeout(5_000),
    });
    expect(invalid.status).toBe(400);
    expect(await invalid.text()).not.toContain(secretLikeValue);

    const drainTimeout = AbortSignal.timeout(5_000);
    const inFlight = request(new URL("/v1/auth/challenges", base), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      signal: drainTimeout,
    });
    const responseArrived = once(inFlight, "response");
    void responseArrived.catch(() => undefined);
    const socketAssigned = once(inFlight, "socket", { signal: drainTimeout });
    inFlight.write('{"provider":"google",');
    await socketAssigned;
    const ready = await fetch(new URL("/ready", base), { signal: drainTimeout });
    expect(await ready.json()).toEqual({ status: "ready" });

    const draining = once(lines, "line", { signal: drainTimeout });
    const drainedExit = once(child, "exit", { signal: drainTimeout });
    void drainedExit.catch(() => undefined);
    child.kill("SIGTERM");
    const [event] = await draining;
    expect(JSON.parse(String(event))).toEqual({ event: "api_draining" });
    inFlight.end('"intent":"register"}');
    const [drainingResponse] = await responseArrived;
    expect(drainingResponse.statusCode).toBe(503);
    let drainingBody = "";
    for await (const chunk of drainingResponse) drainingBody += String(chunk);
    expect(JSON.parse(drainingBody)).toMatchObject({ code: "UNAVAILABLE" });
    const [code, signal] = await drainedExit;
    expect(signal === "SIGTERM" || code === 0 || code === 143).toBe(true);
    await expect(
      fetch(new URL("/health", base), { signal: AbortSignal.timeout(1_000) }),
    ).rejects.toThrow();
    for (const value of [...excluded, secretLikeValue]) expect(logs).not.toContain(value);
    expect(
      logs
        .trim()
        .split("\n")
        .map((line) => JSON.parse(line) as unknown),
    ).toEqual([
      { event: "api_listening", port: listening.port },
      { event: "api_draining" },
      {
        event: "api_error",
        requestId: expect.any(String),
        status: 503,
        method: "POST",
        route: "/v1/auth/challenges",
        error: "ApiError",
        sqlState: null,
      },
    ]);
  } finally {
    if (child.exitCode === null && child.signalCode === null) child.kill("SIGKILL");
    lines.close();
    await exited;
  }
}
