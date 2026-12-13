import { readFileSync } from "node:fs";
import {
  API_ROUTES,
  apiErrorSchema,
  deletionPreparationSchema,
  deletionStatusSchema,
  linkSchema,
  challengeRequestSchema,
  challengeResponseSchema,
  exchangeSchema,
  profileSchema,
  refreshSchema,
  sessionSchema,
} from "@tallylane/contracts";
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
  const example = fixture as Record<string, unknown>;
  expect(challengeRequestSchema.parse(example.challengeRequest).intent).toBe("register");
  expect(challengeResponseSchema.parse(example.challengeResponse).challengeId).toBe(
    exchangeSchema.parse(example.exchangeRequest).challengeId,
  );
  const session = sessionSchema.parse(example.session);
  expect(refreshSchema.parse(example.refreshRequest).refreshToken).toBe(session.refreshToken);
  expect(example.logout).toEqual({
    authorization: `Bearer ${session.accessToken}`,
    status: 204,
    body: null,
  });
  expect(profileSchema.parse(example.profile).signInMethods).toContainEqual({
    id: "81e60ea6-fb3d-4432-b8d3-af08c680f924",
    provider: "google",
    original: true,
  });
  const lifecycle = example.lifecycle as Record<string, unknown>;
  expect(linkSchema.parse(lifecycle.pendingLink).status).toBe("pending");
  expect(linkSchema.parse(lifecycle.confirmedLink).status).toBe("confirmed");
  expect(lifecycle.unlink).toEqual({ status: 204, body: null });
  expect(deletionPreparationSchema.parse(lifecycle.deletionPreparation).id).toBe(
    deletionStatusSchema.parse(lifecycle.deletionStatus).id,
  );
  expect(apiErrorSchema.parse(lifecycle.conflict).code).toBe("CONFLICT");
  expect(session.accessExpiresAt).toBe("2026-12-13T00:10:00.000Z");
});

it("publishes all operations with their identity schemas, security and cache headers", () => {
  const document = JSON.parse(
    readFileSync(new URL("../../../packages/contracts/openapi.v1.json", import.meta.url), "utf8"),
  ) as {
    openapi?: string;
    paths: Record<
      string,
      Record<
        string,
        {
          operationId: string;
          security?: object[];
          requestBody?: { content: Record<string, { schema: { additionalProperties?: boolean } }> };
          responses: Record<string, { headers?: object; content?: object }>;
        }
      >
    >;
    components: { schemas: Record<string, object> };
  };
  expect(document.openapi).toBe("3.1.0");
  expect(Object.keys(document.paths).sort()).toEqual(
    Object.values(API_ROUTES)
      .map((route) => route.replace(":id", "{id}"))
      .sort(),
  );
  expect(document.components.schemas.ApiError).toMatchObject({ additionalProperties: false });
  for (const [path, verb, status] of [
    [API_ROUTES.challenge, "post", "201"],
    [API_ROUTES.exchange, "post", "200"],
    [API_ROUTES.refresh, "post", "200"],
    [API_ROUTES.logout, "delete", "204"],
    [API_ROUTES.profile, "get", "200"],
  ]) {
    const operation = document.paths[path][verb];
    expect(operation.responses[status].headers).toMatchObject({
      "Cache-Control": { schema: { enum: ["no-store"] } },
    });
    if (verb === "post") {
      expect(operation.requestBody?.content["application/json"].schema.additionalProperties).toBe(
        false,
      );
      expect(operation.security).toBeUndefined();
    } else {
      expect(operation.security).toEqual([{ bearer: [] }]);
    }
    expect(operation.responses[status].content === undefined).toBe(status === "204");
  }
});
