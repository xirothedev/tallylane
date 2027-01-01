import { describe, expect, it } from "vitest";
import {
  canonicalBankCode,
  normalizeBankReference,
  normalizedBankCode,
  sepayBankReferenceKey,
  sepayDedupKey,
  sepayProviderKey,
  sepayDuplicateDecision,
} from "./sepay.normalize.js";

describe("canonicalBankCode", () => {
  it("maps common SePay gateway names and bank codes to canonical code", () => {
    expect(canonicalBankCode("Vietcombank")).toBe("VCB");
    expect(canonicalBankCode("MBBank")).toBe("MB");
    expect(canonicalBankCode("MB Bank")).toBe("MB");
    expect(canonicalBankCode("Techcombank")).toBe("TCB");
    expect(canonicalBankCode("TPBank")).toBe("TPB");
    expect(canonicalBankCode("VPBank")).toBe("VPB");
    expect(canonicalBankCode("ACB")).toBe("ACB");
    expect(canonicalBankCode("BIDV")).toBe("BIDV");
    expect(canonicalBankCode("VietinBank")).toBe("CTG");
    expect(canonicalBankCode("KienLongBank")).toBe("KLB");
    expect(canonicalBankCode("970436")).toBe("VCB");
    expect(canonicalBankCode("970422")).toBe("MB");
  });

  it("returns null for unknown bank", () => {
    expect(canonicalBankCode("SomeBank")).toBeNull();
    expect(canonicalBankCode("")).toBeNull();
  });

  it("keeps a normalized raw bank token for unknown gateways", () => {
    expect(normalizedBankCode("Some Bank")).toBe("SOME_BANK");
    expect(normalizedBankCode("MBBank")).toBe("MB");
    expect(normalizedBankCode(null)).toBeNull();
  });
});

describe("normalizeBankReference", () => {
  it("normalizes reference codes for exact comparison", () => {
    expect(normalizeBankReference(" FT25174066530517 ")).toBe("FT25174066530517");
    expect(normalizeBankReference("ft25174066530517")).toBe("FT25174066530517");
    expect(normalizeBankReference("FT 25174 0665")).toBe("FT251740665");
    expect(normalizeBankReference("")).toBeNull();
    expect(normalizeBankReference("   ")).toBeNull();
  });
});

describe("sepayDedupKey", () => {
  it("prefers provider transaction id", () => {
    expect(sepayDedupKey({ provider: "sepay", providerTransactionId: "123" })).toEqual({
      kind: "provider",
      value: "sepay:123",
    });
  });

  it("builds bank reference key when reference is present", () => {
    const tx = {
      provider: "sepay" as const,
      providerTransactionId: "123",
      bankCode: "Vietcombank",
      accountNumber: "0000123456789",
      referenceCode: "FT25174",
      direction: "out" as const,
      amountMinorUnits: 5000n,
      currency: "VND",
    };
    expect(sepayProviderKey(tx)).toBe("sepay:123");
    expect(sepayBankReferenceKey(tx)).toBe("sepay:VCB:0000123456789:out:5000:VND:FT25174");
    expect(sepayDedupKey(tx)).toEqual({
      kind: "bank_reference",
      value: "sepay:VCB:0000123456789:out:5000:VND:FT25174",
    });
  });

  it("prefixes dedup keys with the transaction provider", () => {
    const tx = {
      provider: "shortcuts",
      providerTransactionId: "abc",
      bankCode: "Vietcombank",
      accountNumber: "0000123456789",
      referenceCode: "FT25174",
      direction: "out" as const,
      amountMinorUnits: 5000n,
      currency: "VND",
    };
    expect(sepayBankReferenceKey(tx)).toBe("shortcuts:VCB:0000123456789:out:5000:VND:FT25174");
    expect(sepayDedupKey({ provider: "shortcuts", providerTransactionId: "abc" })).toEqual({
      kind: "provider",
      value: "shortcuts:abc",
    });
  });
});

describe("sepayDuplicateDecision", () => {
  const base = {
    provider: "sepay" as const,
    providerTransactionId: "100",
    bankCode: "MB",
    accountNumber: "012345",
    referenceCode: "FT100",
    direction: "out" as const,
    amountMinorUnits: 5000n,
    currency: "VND",
    occurredAt: "2026-12-08T09:35:00+07:00",
  };

  it("treats same provider transaction id as duplicate", () => {
    expect(sepayDuplicateDecision(base, { ...base, referenceCode: "OTHER" })).toEqual({
      kind: "duplicate",
      reason: "provider_transaction_id",
    });
  });

  it("treats same normalized bank reference + account + direction + amount as duplicate", () => {
    expect(
      sepayDuplicateDecision(base, {
        ...base,
        providerTransactionId: "101",
        referenceCode: " ft100 ",
        bankCode: "MBBank",
      }),
    ).toEqual({ kind: "duplicate", reason: "bank_reference" });
  });

  it("does not merge when references differ", () => {
    expect(
      sepayDuplicateDecision(base, {
        ...base,
        providerTransactionId: "101",
        referenceCode: "FT999",
      }),
    ).toEqual({ kind: "distinct", reason: "reference_conflict" });
  });

  it("flags a possible duplicate when a matching reference lacks exact context", () => {
    expect(
      sepayDuplicateDecision(base, {
        ...base,
        providerTransactionId: "101",
        amountMinorUnits: 6000n,
      }),
    ).toEqual({ kind: "possible", reason: "bank_reference_context" });
    expect(
      sepayDuplicateDecision(base, { ...base, providerTransactionId: "101", accountNumber: null }),
    ).toEqual({ kind: "possible", reason: "bank_reference_context" });
  });

  it("never matches money in with money out", () => {
    expect(
      sepayDuplicateDecision(base, { ...base, providerTransactionId: "101", direction: "in" }),
    ).toEqual({ kind: "distinct", reason: "direction_conflict" });
    expect(
      sepayDuplicateDecision(base, { ...base, providerTransactionId: "101", direction: null }),
    ).toEqual({ kind: "possible", reason: "bank_reference_context" });
  });

  it("flags a possible duplicate when only one side has a reference", () => {
    expect(
      sepayDuplicateDecision(base, {
        ...base,
        providerTransactionId: "101",
        referenceCode: null,
      }),
    ).toEqual({ kind: "possible", reason: "amount_time_account" });
  });

  it("flags possible duplicate when no reference but strong fields match", () => {
    expect(
      sepayDuplicateDecision(
        { ...base, referenceCode: null },
        { ...base, providerTransactionId: "101", referenceCode: null },
      ),
    ).toEqual({ kind: "possible", reason: "amount_time_account" });
  });

  it("does not flag an amount/time possible duplicate when either timestamp is missing", () => {
    expect(
      sepayDuplicateDecision(
        { ...base, referenceCode: null, occurredAt: null },
        { ...base, providerTransactionId: "101", referenceCode: null },
      ),
    ).toEqual({ kind: "distinct", reason: "insufficient_evidence" });
    expect(
      sepayDuplicateDecision(
        { ...base, referenceCode: null },
        { ...base, providerTransactionId: "101", referenceCode: null, occurredAt: null },
      ),
    ).toEqual({ kind: "distinct", reason: "insufficient_evidence" });
  });

  it("ignores partial or malformed timestamps when checking amount/time", () => {
    for (const occurredAt of ["2026-12-08", "2026-12-08 09:40"]) {
      expect(
        sepayDuplicateDecision(
          { ...base, referenceCode: null, occurredAt },
          { ...base, providerTransactionId: "101", referenceCode: null },
        ),
      ).toEqual({ kind: "distinct", reason: "insufficient_evidence" });
    }
  });

  it("compares SePay local timestamps with explicit +07:00 offsets", () => {
    expect(
      sepayDuplicateDecision(
        { ...base, referenceCode: null, occurredAt: "2026-12-08 09:40:00" },
        {
          ...base,
          providerTransactionId: "101",
          referenceCode: null,
          occurredAt: "2026-12-08T09:35:00+07:00",
        },
      ),
    ).toEqual({ kind: "possible", reason: "amount_time_account" });
  });

  it("does not merge amount-only matches", () => {
    expect(
      sepayDuplicateDecision(
        { ...base, referenceCode: null, accountNumber: null },
        {
          ...base,
          providerTransactionId: "101",
          referenceCode: null,
          accountNumber: null,
          occurredAt: "2026-12-08T09:40:00+07:00",
        },
      ),
    ).toEqual({ kind: "distinct", reason: "insufficient_evidence" });
  });
});
