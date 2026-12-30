import { describe, expect, it } from "vitest";
import { normalizeSepayWebhook } from "./sepay.service.js";

describe("normalizeSepayWebhook", () => {
  it("maps SePay webhook payload to normalized transaction", () => {
    const tx = normalizeSepayWebhook({
      id: 92704,
      gateway: "MBBank",
      transactionDate: "2026-12-08 09:35:19",
      accountNumber: "0123456789",
      subAccount: null,
      code: null,
      content: "chuyen tien",
      transferType: "out",
      description: "MB",
      transferAmount: 5000,
      accumulated: 5517,
      referenceCode: "FT25174066530517",
    });
    expect(tx.provider).toBe("sepay");
    expect(tx.providerTransactionId).toBe("92704");
    expect(tx.bankCode).toBe("MB");
    expect(tx.referenceCode).toBe("FT25174066530517");
    expect(tx.direction).toBe("out");
    expect(tx.amountMinorUnits).toBe(5000n);
    expect(tx.currency).toBe("VND");
  });

  it("stores normalized bank codes and rejects fractional or unsafe amounts", () => {
    const tx = normalizeSepayWebhook({
      id: "92705",
      gateway: "MB Bank",
      transferAmount: "005000",
      accumulated: 5000,
    });
    expect(tx.bankCode).toBe("MB");
    expect(tx.amountMinorUnits).toBe(5000n);

    expect(
      normalizeSepayWebhook({ id: "92706", gateway: "Some Bank", transferAmount: "10.5" })
        .amountMinorUnits,
    ).toBeNull();
    expect(
      normalizeSepayWebhook({ id: "92707", gateway: "Some Bank", transferAmount: 1.5 })
        .amountMinorUnits,
    ).toBeNull();
    expect(
      normalizeSepayWebhook({
        id: "92708",
        gateway: "Some Bank",
        transferAmount: 2 ** 53,
      }).amountMinorUnits,
    ).toBeNull();
    expect(normalizeSepayWebhook({ id: "92709", gateway: "Some Bank" }).bankCode).toBe("SOME_BANK");
  });
});
