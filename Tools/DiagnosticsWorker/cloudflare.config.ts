import { bindings, defineConfig, triggers } from "cf/config";

export default defineConfig(({ mode }) => {
  if (mode === "production") throw new Error("Diagnostics production has separate acceptance requirements");
  const id = process.env.TALLYLANE_DIAGNOSTICS_D1_ID;
  if (!id) throw new Error("Set TALLYLANE_DIAGNOSTICS_D1_ID to the isolated staging database");
  return {
    worker: {
      name: "tallylane-diagnostics-staging",
      entrypoint: "./worker.mjs",
      compatibilityDate: "2026-12-13",
      triggers: [triggers.scheduled({ schedule: "15 * * * *" })],
      env: { DB: bindings.d1({ id, name: "tallylane-diagnostics-staging" }) },
    },
  };
});
