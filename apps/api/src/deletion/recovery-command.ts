import { readFile, writeFile } from "node:fs/promises";
import { readConfiguration } from "../configuration.js";
import { Database } from "../database.js";
import { credentialHash } from "../identity/credentials.js";
import { exportDeletionEvidence, reconcileDeletionEvidence } from "./deletion-recovery.js";

let database: Database | undefined;
try {
  const config = readConfiguration(process.env);
  if (!config.local || !config.SYNTHETIC_PROOF_SECRET) throw new Error("Local synthetic use only");
  const [command, path] = process.argv.slice(2);
  if (!path) throw new Error("An evidence file is required");
  database = new Database(config);
  if (command === "export") {
    const evidence = await exportDeletionEvidence(database);
    await writeFile(path, evidence, { mode: 0o600, flag: "wx" });
    console.log(await credentialHash(evidence));
  } else if (command === "reconcile" && config.DELETION_RECOVERY_DIGEST) {
    await reconcileDeletionEvidence(
      database,
      await readFile(path, "utf8"),
      config.DELETION_RECOVERY_DIGEST,
    );
  } else {
    throw new Error("Invalid recovery command");
  }
} catch {
  console.error(JSON.stringify({ event: "deletion_recovery_failed" }));
  process.exitCode = 1;
} finally {
  await database?.client.close();
}
