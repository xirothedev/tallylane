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

export type TransactionIdentity = Omit<SepayTransaction, "provider"> & {
  provider: string;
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

type NormalizedIdentity = {
  reference: string | null;
  bank: string | null;
  account: string | null;
  direction: SepayDirection | null;
  amount: string | null;
  currency: string | null;
};

function normalizedIdentity(tx: TransactionIdentity): NormalizedIdentity {
  return {
    reference: normalizeBankReference(tx.referenceCode),
    bank: normalizedBankCode(tx.bankCode),
    account: normalizeAccount(tx.accountNumber),
    direction: tx.direction ?? null,
    amount: normalizeAmount(tx.amountMinorUnits),
    currency: (tx.currency ?? "").trim().toUpperCase() || null,
  };
}

export function providerTransactionKey(
  tx: Pick<TransactionIdentity, "provider" | "providerTransactionId">,
): string {
  return `${tx.provider}:${tx.providerTransactionId}`;
}

export function sepayProviderKey(tx: Pick<SepayTransaction, "providerTransactionId">): string {
  return `sepay:${tx.providerTransactionId}`;
}

export function bankReferenceKey(tx: TransactionIdentity): string | null {
  const identity = normalizedIdentity(tx);
  if (
    !identity.reference ||
    !identity.bank ||
    !identity.account ||
    !identity.direction ||
    !identity.amount ||
    !identity.currency
  ) {
    return null;
  }
  return [
    identity.bank,
    identity.account,
    identity.direction,
    identity.amount,
    identity.currency,
    identity.reference,
  ].join(":");
}

export function sepayBankReferenceKey(tx: TransactionIdentity): string | null {
  const key = bankReferenceKey(tx);
  return key ? `${tx.provider}:${key}` : null;
}

export function sepayDedupKey(tx: TransactionIdentity): {
  kind: "provider" | "bank_reference";
  value: string;
} {
  const refKey = sepayBankReferenceKey(tx);
  if (refKey) return { kind: "bank_reference", value: refKey };
  return { kind: "provider", value: providerTransactionKey(tx) };
}

export type DuplicateDecision =
  | { kind: "duplicate"; reason: "provider_transaction_id" | "bank_reference" }
  | { kind: "possible"; reason: "amount_time_account" | "bank_reference_context" }
  | {
      kind: "distinct";
      reason: "direction_conflict" | "reference_conflict" | "insufficient_evidence";
    };
export type DuplicateReason = DuplicateDecision["reason"];
export type PossibleDuplicateReason = Extract<DuplicateDecision, { kind: "possible" }>["reason"];

const LOCAL_DATETIME_PATTERN =
  /^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,3}))?$/;
const ZONED_DATETIME_PATTERN =
  /^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})$/;

function occurredAtMilliseconds(value: string | null | undefined): number {
  if (!value) return NaN;
  const trimmed = value.trim();
  const local = LOCAL_DATETIME_PATTERN.exec(trimmed);
  if (local) {
    const fraction = local[7] ? `.${local[7].padEnd(3, "0")}` : "";
    // SePay transaction timestamps omit a zone and use Vietnam local time (UTC+7).
    return Date.parse(
      `${local[1]}-${local[2]}-${local[3]}T${local[4]}:${local[5]}:${local[6]}${fraction}+07:00`,
    );
  }
  if (!ZONED_DATETIME_PATTERN.test(trimmed)) return NaN;
  return Date.parse(trimmed.replace(" ", "T"));
}

export function sepayDuplicateDecision(
  incoming: TransactionIdentity,
  existing: TransactionIdentity,
): DuplicateDecision {
  if (
    incoming.provider === existing.provider &&
    incoming.providerTransactionId === existing.providerTransactionId
  ) {
    return { kind: "duplicate", reason: "provider_transaction_id" };
  }

  const incomingIdentity = normalizedIdentity(incoming);
  const existingIdentity = normalizedIdentity(existing);
  // Money in and money out are never one bank entry. Both legs of an own-account transfer can
  // carry the same reference.
  if (
    incomingIdentity.direction &&
    existingIdentity.direction &&
    incomingIdentity.direction !== existingIdentity.direction
  ) {
    return { kind: "distinct", reason: "direction_conflict" };
  }
  const sameDirection =
    !!incomingIdentity.direction && incomingIdentity.direction === existingIdentity.direction;
  const sameAmount =
    !!incomingIdentity.amount &&
    incomingIdentity.amount === existingIdentity.amount &&
    !!incomingIdentity.currency &&
    incomingIdentity.currency === existingIdentity.currency;
  const sameAccount =
    !!incomingIdentity.account && incomingIdentity.account === existingIdentity.account;
  const sameBank = !!incomingIdentity.bank && incomingIdentity.bank === existingIdentity.bank;
  const bankConflict =
    !!incomingIdentity.bank &&
    !!existingIdentity.bank &&
    incomingIdentity.bank !== existingIdentity.bank;

  if (incomingIdentity.reference && existingIdentity.reference) {
    if (incomingIdentity.reference !== existingIdentity.reference) {
      return { kind: "distinct", reason: "reference_conflict" };
    }
    if (sameDirection && sameAmount && sameAccount && sameBank) {
      return { kind: "duplicate", reason: "bank_reference" };
    }
    // A matching reference without the complete exact context is review-only,
    // whether context is missing or conflicting. Never auto-merge.
    return { kind: "possible", reason: "bank_reference_context" };
  }

  const inTime = occurredAtMilliseconds(incoming.occurredAt);
  const exTime = occurredAtMilliseconds(existing.occurredAt);
  const sameTime =
    Number.isFinite(inTime) &&
    Number.isFinite(exTime) &&
    Math.abs(inTime - exTime) <= 15 * 60 * 1000;

  // Without a complete reference context, only flag a possible duplicate for
  // review. Never auto-merge on amount, time, account, or content alone.
  if (sameDirection && sameAmount && sameAccount && sameTime && !bankConflict) {
    return { kind: "possible", reason: "amount_time_account" };
  }

  return { kind: "distinct", reason: "insufficient_evidence" };
}
