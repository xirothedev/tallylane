import { describe, expect, it } from "vitest";
import { RedactionVault } from "../src/redaction/redaction-vault.js";

describe("RedactionVault", () => {
  it("is stable per value and typed", () => {
    const vault = new RedactionVault();
    expect(vault.token("0912 345 678", "phone")).toBe("{{p1:phone}}");
    expect(vault.token("0912 345 678", "phone")).toBe("{{p1:phone}}");
    expect(vault.token("a@b.com", "email")).toBe("{{p2:email}}");
  });

  it("restores a round trip and does not guess unknown tokens", () => {
    const vault = new RedactionVault();
    const phone = vault.token("0912 345 678", "phone");
    const email = vault.token("a@b.com", "email");
    expect(vault.restore(`Gọi ${phone}, mail ${email}.`)).toBe("Gọi 0912 345 678, mail a@b.com.");
    expect(vault.restore("{{p9:person}}")).toBe("{{p9:person}}");
  });
});
