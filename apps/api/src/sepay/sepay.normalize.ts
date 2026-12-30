export type SepayDirection = "in" | "out";

export type SepayTransaction = {
  provider: "sepay";
  providerTransactionId: string;
  bankCode?: string | null;
  accountNumber?: string | null;
  subAccount?: string | null;
  referenceCode?: string | null;
  content?: string | null;
  description?: string | null;
  direction?: SepayDirection | null;
  amountMinorUnits?: bigint | null;
  accumulatedMinorUnits?: bigint | null;
  currency?: string | null;
  occurredAt?: string | null;
};

const BANK_ALIASES: Record<string, string> = {
  VCB: "VCB",
  VIETCOMBANK: "VCB",
  NH_TMCP_NGOAI_THUONG_VIET_NAM: "VCB",
  "970436": "VCB",
  MB: "MB",
  MBBANK: "MB",
  MB_BANK: "MB",
  NH_TMCP_QUAN_DOI: "MB",
  "970422": "MB",
  TCB: "TCB",
  TECHCOMBANK: "TCB",
  "970407": "TCB",
  TPB: "TPB",
  TPBANK: "TPB",
  TIEN_PHONG: "TPB",
  "970423": "TPB",
  VPB: "VPB",
  VPBANK: "VPB",
  "970432": "VPB",
  ACB: "ACB",
  "970416": "ACB",
  BIDV: "BIDV",
  "970418": "BIDV",
  CTG: "CTG",
  VIETINBANK: "CTG",
  ICB: "CTG",
  "970415": "CTG",
  STB: "STB",
  SACOMBANK: "STB",
  "970403": "STB",
  MSB: "MSB",
  "970426": "MSB",
  OCB: "OCB",
  "970448": "OCB",
  KLB: "KLB",
  KIENLONGBANK: "KLB",
  KIEN_LONGBANK: "KLB",
  "970452": "KLB",
  HDB: "HDB",
  HDBANK: "HDB",
  "970437": "HDB",
  SHB: "SHB",
  "970443": "SHB",
  VIB: "VIB",
  "970441": "VIB",
  NAB: "NAB",
  NAMABANK: "NAB",
  "970428": "NAB",
  PGB: "PGB",
  PGBANK: "PGB",
  "970430": "PGB",
  EIB: "EIB",
  EXIMBANK: "EIB",
  "970431": "EIB",
  ABB: "ABB",
  ABBANK: "ABB",
  "970425": "ABB",
  SEAB: "SEAB",
  SEABANK: "SEAB",
  "970468": "SEAB",
  BAB: "BAB",
  BACABANK: "BAB",
  "970409": "BAB",
  LPB: "LPB",
  LPBANK: "LPB",
  "970449": "LPB",
  SHBVN: "SHBVN",
  SHINHAN: "SHBVN",
  SHINHANBANK: "SHBVN",
  "970424": "SHBVN",
};

function normalizeToken(value: string): string {
  return value
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

export function canonicalBankCode(input: string | null | undefined): string | null {
  if (!input) return null;
  const token = normalizeToken(input);
  if (!token) return null;
  return BANK_ALIASES[token] ?? null;
}

export function normalizedBankCode(input: string | null | undefined): string | null {
  if (!input) return null;
  return canonicalBankCode(input) ?? (normalizeToken(input) || null);
}

export function normalizeBankReference(input: string | null | undefined): string | null {
  if (input == null) return null;
  const normalized = input.trim().toUpperCase().replace(/\s+/g, "");
  return normalized.length > 0 ? normalized : null;
}

function normalizeAccount(value: string | null | undefined): string | null {
  if (value == null) return null;
  const digits = value.replace(/\D+/g, "");
  if (digits.length >= 4) return digits;
  const token = normalizeToken(value);
  return token.length > 0 ? token : null;
}

function normalizeAmount(amount: bigint | null | undefined): string | null {
  if (amount == null) return null;
  return amount.toString();
}

export function sepayProviderKey(tx: Pick<SepayTransaction, "providerTransactionId">): string {
  return `sepay:${tx.providerTransactionId}`;
}

export function bankReferenceKey(tx: SepayTransaction): string | null {
  const ref = normalizeBankReference(tx.referenceCode);
  const bank = normalizedBankCode(tx.bankCode);
  const account = normalizeAccount(tx.accountNumber);
  const direction = tx.direction ?? null;
  const amount = normalizeAmount(tx.amountMinorUnits);
  const currency = (tx.currency ?? "").trim().toUpperCase() || null;
  if (!ref || !bank || !account || !direction || !amount || !currency) return null;
  return [bank, account, direction, amount, currency, ref].join(":");
}

export function sepayBankReferenceKey(tx: SepayTransaction): string | null {
  const key = bankReferenceKey(tx);
  return key ? `sepay:${key}` : null;
}

export function sepayDedupKey(tx: SepayTransaction): {
  kind: "provider" | "bank_reference";
  value: string;
} {
  const refKey = sepayBankReferenceKey(tx);
  if (refKey) return { kind: "bank_reference", value: refKey };
  return { kind: "provider", value: sepayProviderKey(tx) };
}

export type DuplicateDecision =
  | { kind: "duplicate"; reason: "provider_transaction_id" | "bank_reference" }
  | { kind: "possible"; reason: "amount_time_account" | "bank_reference_context" }
  | { kind: "distinct"; reason: "reference_conflict" | "insufficient_evidence" };

export function sepayDuplicateDecision(
  incoming: SepayTransaction,
  existing: SepayTransaction,
): DuplicateDecision {
  if (
    incoming.provider === existing.provider &&
    incoming.providerTransactionId === existing.providerTransactionId
  ) {
    return { kind: "duplicate", reason: "provider_transaction_id" };
  }

  const inRef = normalizeBankReference(incoming.referenceCode);
  const exRef = normalizeBankReference(existing.referenceCode);
  const inBank = normalizedBankCode(incoming.bankCode);
  const exBank = normalizedBankCode(existing.bankCode);
  const inAccount = normalizeAccount(incoming.accountNumber);
  const exAccount = normalizeAccount(existing.accountNumber);
  const inAmount = normalizeAmount(incoming.amountMinorUnits);
  const exAmount = normalizeAmount(existing.amountMinorUnits);
  const inCurrency = (incoming.currency ?? "").trim().toUpperCase() || null;
  const exCurrency = (existing.currency ?? "").trim().toUpperCase() || null;
  const sameDirection =
    !!incoming.direction && !!existing.direction && incoming.direction === existing.direction;
  const sameAmount =
    !!inAmount && !!exAmount && inAmount === exAmount && !!inCurrency && inCurrency === exCurrency;
  const sameAccount = !!inAccount && !!exAccount && inAccount === exAccount;
  const sameBank = !!inBank && !!exBank && inBank === exBank;
  const bankConflict = !!inBank && !!exBank && inBank !== exBank;

  if (inRef && exRef) {
    if (inRef !== exRef) return { kind: "distinct", reason: "reference_conflict" };
    if (sameDirection && sameAmount && sameAccount && sameBank) {
      return { kind: "duplicate", reason: "bank_reference" };
    }
    // A matching reference without the complete exact context is review-only,
    // whether context is missing or conflicting. Never auto-merge.
    return { kind: "possible", reason: "bank_reference_context" };
  }

  const inTime = incoming.occurredAt ? Date.parse(incoming.occurredAt) : NaN;
  const exTime = existing.occurredAt ? Date.parse(existing.occurredAt) : NaN;
  const sameTime =
    !Number.isFinite(inTime) ||
    !Number.isFinite(exTime) ||
    Math.abs(inTime - exTime) <= 15 * 60 * 1000;

  // Without a complete reference context, only flag a possible duplicate for
  // review. Never auto-merge on amount, time, account, or content alone.
  if (sameDirection && sameAmount && sameAccount && sameTime && !bankConflict) {
    return { kind: "possible", reason: "amount_time_account" };
  }

  return { kind: "distinct", reason: "insufficient_evidence" };
}
