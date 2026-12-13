import { spawn } from "node:child_process";
import { once } from "node:events";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { expect, it } from "vitest";

const DATABASE_URL = process.env.TEST_DATABASE_URL;

it.skipIf(!DATABASE_URL)(
  "starts the compiled API and closes its HTTP listener on SIGTERM",
  async () => {
    const child = spawn(
      process.execPath,
      [fileURLToPath(new URL("../dist/main.js", import.meta.url))],
      {
        env: { NODE_ENV: "test", API_ENV: "test", PORT: "0", DATABASE_URL },
        stdio: ["ignore", "pipe", "inherit"],
      },
    );
    const exited = once(child, "exit");
    const lines = createInterface({ input: child.stdout });
    const timeout = AbortSignal.timeout(5_000);
    try {
      const listening = await Promise.race([
        once(lines, "line", { signal: timeout }).then(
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
      const health = await fetch(new URL("/health", base), { signal: timeout });
      expect(await health.json()).toEqual({ status: "ok", service: "tallylane-api" });
      expect((await fetch(new URL("/ready", base), { signal: timeout })).status).toBe(200);
      child.kill("SIGTERM");
      const [code, signal] = await once(child, "exit", { signal: timeout });
      expect(signal === "SIGTERM" || code === 0 || code === 143).toBe(true);
      await expect(
        fetch(new URL("/health", base), { signal: AbortSignal.timeout(1_000) }),
      ).rejects.toThrow();
    } finally {
      if (child.exitCode === null && child.signalCode === null) child.kill("SIGKILL");
      lines.close();
      await exited;
    }
  },
  7_000,
);
