import { expect, test } from "vitest";
import { shouldLabelForecastPreview } from "./public-release";

test("an available store listing leaves the example labeled preview until its features are verified", () => {
  expect(
    shouldLabelForecastPreview({
      availability: "available",
      release: { version: "1.0", storeUrl: "https://example.com/store" },
      platforms: [],
      features: [{ id: "spending-forecast", status: "available" }],
    }),
  ).toBe(true);
});
