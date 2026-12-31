const nestedErrorKeys = ["cause", "details", "error", "commitError", "queryError"] as const;

/// Reads a PostgreSQL SQLSTATE through ORM wrappers such as RUNTIME.TRANSACTION_COMMIT_FAILED.
export function sqlState(error: unknown, seen = new Set<unknown>()): string | undefined {
  if (typeof error !== "object" || error === null || seen.has(error)) return undefined;
  seen.add(error);
  const record = error as Record<string, unknown>;
  if (typeof record.sqlState === "string") return record.sqlState;
  for (const key of nestedErrorKeys) {
    const nested = record[key];
    if (typeof nested !== "object" || nested === null) continue;
    const state = sqlState(nested, seen);
    if (state) return state;
  }
  return undefined;
}
