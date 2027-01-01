const nestedErrorKeys = ["cause", "details", "commitError", "rollbackError", "meta"] as const;

function findSqlState(error: unknown, seen: Set<unknown>): string | undefined {
  if (typeof error !== "object" || error === null || seen.has(error)) return undefined;
  seen.add(error);
  const record = error as Record<string, unknown>;
  if (typeof record.sqlState === "string") return record.sqlState;
  // Drivers report the conflicts worth retrying as a plain `code`.
  if (record.code === "40001" || record.code === "40P01") return record.code;
  for (const key of nestedErrorKeys) {
    const state = findSqlState(record[key], seen);
    if (state) return state;
  }
  return undefined;
}

/** Reads a PostgreSQL SQLSTATE through ORM wrappers such as RUNTIME.TRANSACTION_COMMIT_FAILED. */
export function sqlState(error: unknown): string | undefined {
  return findSqlState(error, new Set());
}
