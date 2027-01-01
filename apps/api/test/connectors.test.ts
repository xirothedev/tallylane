import { connectorConsentSchema, connectorListSchema, skillListSchema } from "@tallylane/contracts";
import { describe, expect, it } from "vitest";
import { ConnectorLinks, type ConnectorAuthorizer } from "../src/connectors/connector-links.js";
import { ApiError } from "../src/http/api-error.filter.js";

const consent = connectorConsentSchema.parse({
  approved: true,
  disclosure: "connector-link-v1",
});

class FakeAuthorizer implements ConnectorAuthorizer {
  readonly calls: string[] = [];

  configured(id: string) {
    return id === "context7";
  }

  async authorize(accountId: string, id: string) {
    this.calls.push(`${accountId}:${id}`);
  }
}

describe("connector links", () => {
  it("lists unavailable connectors and hides skills until a fake MCP link succeeds", async () => {
    const closed = new ConnectorLinks();
    const listed = connectorListSchema.parse(closed.list("account-a"));
    expect(listed.connectors.every((item) => item.status === "unavailable")).toBe(true);
    expect(skillListSchema.parse(closed.skills("account-a")).skills).toEqual([]);
    await expect(closed.link("account-a", "google-drive", consent)).rejects.toBeInstanceOf(
      ApiError,
    );

    const authorizer = new FakeAuthorizer();
    const links = new ConnectorLinks(authorizer);
    expect(links.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "unlinked",
    );
    const linked = await links.link("account-a", "context7", consent);
    expect(linked.status).toBe("linked");
    expect(authorizer.calls).toEqual(["account-a:context7"]);
    expect(links.skills("account-a").skills).toEqual([
      { id: "context7-docs", connectorId: "context7", title: "Context7 docs" },
    ]);
    expect(links.skills("account-b").skills).toEqual([]);
    expect(links.revoke("account-a", "context7").status).toBe("unlinked");
    expect(links.skills("account-a").skills).toEqual([]);
  });

  it("rejects a link that does not carry the disclosure consent", async () => {
    const links = new ConnectorLinks(new FakeAuthorizer());
    await expect(
      links.link("account-a", "context7", {
        approved: false,
        disclosure: "connector-link-v1",
      } as never),
    ).rejects.toMatchObject({ code: "FORBIDDEN" });
    expect(() =>
      connectorConsentSchema.parse({ approved: false, disclosure: "connector-link-v1" }),
    ).toThrow();
  });
});
