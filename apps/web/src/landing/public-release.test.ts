import { expect, test } from "vitest";
import { shouldLabelForecastPreview } from "./public-release";
import { featureIds } from "./release-features";

test("an available store listing leaves the example labeled preview until its features are verified", () => {
  expect(
    shouldLabelForecastPreview(
      {
        availability: "available",
        release: { version: "1.0", storeUrl: "https://example.com/store" },
        platforms: [],
        features: [{ id: "spending-forecast", status: "available" }],
      },
      [featureIds[0]],
    ),
  ).toBe(false);
});

test("an available store listing keeps the preview label while a feature is unverified", () => {
  expect(
    shouldLabelForecastPreview(
      {
        availability: "available",
        release: { version: "1.0", storeUrl: "https://example.com/store" },
        platforms: [],
        features: [{ id: "spending-forecast", status: "available" }],
      },
      featureIds,
    ),
  ).toBe(true);
});

test("an unverified release always keeps the preview label", () => {
  expect(
    shouldLabelForecastPreview(
      {
        availability: "unverified",
        release: null,
        platforms: [],
        features: [],
      },
      [],
    ),
  ).toBe(true);
});
