/** PostgreSQL text and JSON cannot store NUL or an unpaired surrogate. */
export function isStorable(value: unknown): boolean {
  if (typeof value === "string") return !value.includes("\0") && value.isWellFormed();
  if (Array.isArray(value)) return value.every(isStorable);
  if (typeof value !== "object" || value === null) return true;
  return Object.entries(value).every(([key, item]) => isStorable(key) && isStorable(item));
}
export const unstorableMessage = "Text contains characters that cannot be stored";
