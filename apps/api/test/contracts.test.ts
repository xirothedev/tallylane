import { readFileSync } from "node:fs";
import { profileSchema, sessionSchema } from "@tallylane/contracts";
import { expect, it } from "vitest";

it("publishes valid synthetic profile and session examples", () => {
  const fixture: unknown = JSON.parse(
    readFileSync(
      new URL("../../../packages/contracts/fixtures/v1/identity.json", import.meta.url),
      "utf8",
    ),
  );
  expect(fixture).toMatchObject({
    profile: expect.any(Object),
    session: expect.any(Object),
  });
  const { profile, session } = fixture as { profile: unknown; session: unknown };
  expect(profileSchema.parse(profile).signInMethods).toContainEqual({
    provider: "google",
    original: true,
  });
  expect(sessionSchema.parse(session).accessExpiresAt).toBe("2026-12-13T00:10:00.000Z");
});
