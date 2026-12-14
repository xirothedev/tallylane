import { expect, test } from "vitest";
import bundle from "../../../../docs/handoffs/release-data.v1.json";
import { assertReleaseData } from "./release-validation";

test("the checked-in bundle passes release validation", () => {
  expect(() => assertReleaseData(bundle)).not.toThrow();
});

test("a public release requires a version, a store URL, and evidence", () => {
  expect(() =>
    assertReleaseData({
      schemaVersion: 1,
      availability: "available",
      release: null,
      platforms: [],
      features: [],
    }),
  ).toThrow(/\/release/);
});

test("release evidence rejects an impossible calendar date", () => {
  expect(() =>
    assertReleaseData({
      schemaVersion: 1,
      availability: "available",
      release: {
        version: "1.0",
        storeUrl: "https://example.com/store",
        evidence: {
          sourceUrl: "https://example.com/release",
          verifiedOn: "2026-02-30",
        },
      },
      platforms: [],
      features: [],
    }),
  ).toThrow(/\/release\/evidence\/verifiedOn/);
});
