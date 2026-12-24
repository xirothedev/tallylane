/** v8 updateFirst/deleteFirst return null when no row matched; v7 update/delete threw. */
export function requireRow<T>(row: T | null, message = "Record not found"): T {
  if (row === null) throw new Error(message);
  return row;
}

/** PostgreSQL unique-violation SQLSTATE (Prisma 7 P2002). */
export function isUniqueViolation(error: unknown): boolean {
  return isSqlState(error, "23505");
}

/** PostgreSQL serialization/deadlock SQLSTATEs (Prisma 7 P2034 / P2010 40001, 40P01). */
export function isTransactionConflict(error: unknown): boolean {
  return isSqlState(error, "40001") || isSqlState(error, "40P01");
}

export function isSqlState(error: unknown, sqlState: string): boolean {
  if (typeof error === "object" && error !== null && "sqlState" in error) {
    return (error as { sqlState?: unknown }).sqlState === sqlState;
  }
  if (typeof error === "object" && error !== null && "cause" in error) {
    return isSqlState((error as { cause?: unknown }).cause, sqlState);
  }
  return false;
}
