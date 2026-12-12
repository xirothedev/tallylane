import { describe, expect, it } from "vitest";
import { AppService } from "../src/app.service.js";

describe("AppService", () => {
  it("reports healthy", () => {
    expect(new AppService().health()).toEqual({
      status: "ok",
      service: "tallylane-api",
    });
  });
});
