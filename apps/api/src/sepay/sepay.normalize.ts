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

export function sepayBankReferenceKey(tx: SepayTransaction): string | null {
  const ref = normalizeBankReference(tx.referenceCode);
  if (!ref) return null;
  const bank = canonicalBankCode(tx.bankCode) ?? normalizeToken(tx.bankCode ?? "");
  const account = normalizeAccount(tx.accountNumber) ?? "";
  const direction = tx.direction ?? "";
  const amount = normalizeAmount(tx.amountMinorUnits) ?? "";
  const currency = (tx.currency ?? "").toUpperCase();
  return ["sepay", bank || "unknown", account, direction, amount, currency, ref].join(":");
}

export function sepayDedupKey(
  tx: SepayTransaction,
): { kind: "provider" | "bank_reference"; value: string } {
  const refKey = sepayBankReferenceKey(tx);
  if (refKey) return { kind: "bank_reference", value: refKey };
  return { kind: "provider", value: sepayProviderKey(tx) };
}

export type DuplicateDecision =
  | { kind: "duplicate"; reason: "provider_transaction_id" | "bank_reference" }
  | { kind: "possible"; reason: "amount_time_account" }
  | { kind: "distinct"; reason: "reference_conflict" | "insufficient_evidence" };

export function sepayDuplicateDecision(
  incoming: SepayTransaction,
  existing: SepayTransaction,
): DuplicateDecision {
  if (incoming.provider === "sepay" && incoming.providerTransactionId === existing.providerTransactionId) {
    return { kind: "duplicate", reason: "provider_transaction_id" };
  }

  const inRef = normalizeBankReference(incoming.referenceCode);
  const exRef = normalizeBankReference(existing.referenceCode);
  const inBank = canonicalBankCode(incoming.bankCode);
  const exBank = canonicalBankCode(existing.bankCode);
  const inAccount = normalizeAccount(incoming.accountNumber);
  const exAccount = normalizeAccount(existing.accountNumber);
  const sameDirection = !!incoming.direction && incoming.direction === existing.direction;
  const sameAmount =
    incoming.currency === existing.currency &&
    normalizeAmount(incoming.amountMinorUnits) !== null &&
    normalizeAmount(incoming.amountMinorUnits) === normalizeAmount(existing.amountMinorUnits);

  const accountKnown = !!inAccount && !!exAccount;
  const accountConflict = accountKnown && inAccount !== exAccount;
  const accountCompatible = !accountKnown || inAccount === exAccount;
  const bankKnown = !!inBank && !!exBank;
  const bankConflict = bankKnown && inBank !== exBank;
  const bankCompatible = !bankKnown || inBank === exBank;

  if (inRef && exRef) {
    if (inRef === exRef && sameDirection && sameAmount && accountCompatible && bankCompatible) {
      return { kind: "duplicate", reason: "bank_reference" };
    }
    if (inRef !== exRef) {
      return { kind: "distinct", reason: "reference_conflict" };
    }
    return { kind: "distinct", reason: "reference_conflict" };
  }

  // No reliable reference: only flag possible when core fields align.
  if (!inRef && !exRef && sameDirection && sameAmount && accountKnown && inAccount === exAccount && !bankConflict) {
    const inTime = incoming.occurredAt ? Date.parse(incoming.occurredAt) : NaN;
    const exTime = existing.occurredAt ? Date.parse(existing.occurredAt) : NaN;
    if (Number.isFinite(inTime) && Number.isFinite(exTime)) {
      const diff = Math.abs(inTime - exTime);
      if (diff <= 15 * 60 * 1000) return { kind: "possible", reason: "amount_time_account" };
    } else {
      return { kind: "possible", reason: "amount_time_account" };
    }
  }

  if (accountConflict || bankConflict) return { kind: "distinct", reason: "insufficient_evidence" };
  return { kind: "distinct", reason: "insufficient_evidence" };
}
