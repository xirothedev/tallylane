/** What one account may keep. Each limit bounds live data; deleting makes room again. */
export const ACCOUNT_RECORD_LIMIT = 10_000;
/** Stored (compressed) size of all record payloads. */
export const ACCOUNT_RECORD_BYTE_LIMIT = 100 * 1_024 * 1_024;
/** Stored size of all attachments, as base64. */
export const ACCOUNT_ATTACHMENT_BYTE_LIMIT = 200 * 1_024 * 1_024;
export const ACCOUNT_MANUAL_TRANSACTION_LIMIT = 10_000;

export const DEFAULT_PAGE_SIZE = 100;
/** Hosted functions cap a response at 4.5 MB. */
export const PAGE_BYTE_BUDGET = 3 * 1_024 * 1_024;

/**
 * Takes rows, measured one past the page size, until the page is full by count or by bytes.
 * The first row always fits, so paging cannot stall.
 */
export function cutPage<Row extends { bytes: number }>(rows: Row[], limit: number) {
  let bytes = 0;
  let count = 0;
  for (const row of rows.slice(0, limit)) {
    bytes += row.bytes;
    if (count > 0 && bytes > PAGE_BYTE_BUDGET) break;
    count += 1;
  }
  return { page: rows.slice(0, count), hasMore: rows.length > count };
}
