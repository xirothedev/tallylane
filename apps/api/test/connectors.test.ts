import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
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
    expect((await links.revoke("account-a", "context7")).status).toBe("unlinked");
    expect(links.skills("account-a").skills).toEqual([]);
  });

  it("opens no link store unless one is configured, whatever the process environment says", async () => {
    const storePath = join(mkdtempSync(join(tmpdir(), "connector-links-")), "links.json");
    writeFileSync(storePath, JSON.stringify({ "account-a": ["context7"] }));
    const previous = process.env.CONNECTOR_LINK_STORE;
    process.env.CONNECTOR_LINK_STORE = storePath;
    try {
      const links = new ConnectorLinks(new FakeAuthorizer());
      expect(links.skills("account-a").skills).toEqual([]);
    } finally {
      if (previous === undefined) delete process.env.CONNECTOR_LINK_STORE;
      else process.env.CONNECTOR_LINK_STORE = previous;
    }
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

  it("reloads linked connectors from the local store after a new process", async () => {
    const storePath = join(mkdtempSync(join(tmpdir(), "tallylane-connectors-")), "links.json");
    const authorizer = new FakeAuthorizer();
    const first = new ConnectorLinks(authorizer, storePath);
    await first.link("account-a", "context7", consent);
    const second = new ConnectorLinks(authorizer, storePath);
    expect(second.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "linked",
    );
    expect(second.skills("account-a").skills).toEqual([
      { id: "context7-docs", connectorId: "context7", title: "Context7 docs" },
    ]);
    await second.revoke("account-a", "context7");
    const third = new ConnectorLinks(authorizer, storePath);
    expect(third.skills("account-a").skills).toEqual([]);
  });

  it("starts with no links when the local store is unreadable", () => {
    const storePath = join(mkdtempSync(join(tmpdir(), "tallylane-connectors-")), "links.json");
    writeFileSync(storePath, "{not-json");
    const links = new ConnectorLinks(new FakeAuthorizer(), storePath);
    expect(links.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "unlinked",
    );
    expect(links.skills("account-a").skills).toEqual([]);
  });

  it("does not report a stored link when the authorizer is no longer configured", async () => {
    const storePath = join(mkdtempSync(join(tmpdir(), "tallylane-connectors-")), "links.json");
    const first = new ConnectorLinks(new FakeAuthorizer(), storePath);
    await first.link("account-a", "context7", consent);
    const closed = new ConnectorLinks(undefined, storePath);
    expect(closed.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "unavailable",
    );
    expect(closed.skills("account-a").skills).toEqual([]);
  });
});
