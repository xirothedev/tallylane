import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import {
  connectorListSchema,
  skillListSchema,
  type ConnectorConsent,
  type ConnectorId,
  type ConnectorLink,
  type ConnectorList,
  type SkillList,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";

const catalog = [
  { id: "google-drive", kind: "google", scopes: ["drive.readonly"] },
  { id: "google-calendar", kind: "google", scopes: ["calendar.readonly"] },
  { id: "context7", kind: "mcp", scopes: ["docs.read"] },
] as const satisfies readonly Omit<ConnectorLink, "status">[];

const skillsByConnector = {
  context7: [{ id: "context7-docs", connectorId: "context7", title: "Context7 docs" }],
} as const;

const connectorIds = new Set<string>(catalog.map((item) => item.id));

/** Completes a link only after the server has authorized the provider. */
export interface ConnectorAuthorizer {
  configured(id: ConnectorId): boolean;
  authorize(accountId: string, id: ConnectorId): Promise<void>;
}

/** Default authorizer: no provider credentials are configured, so linking stays unavailable. */
export class UnavailableConnectorAuthorizer implements ConnectorAuthorizer {
  configured(): boolean {
    return false;
  }

  authorize(): Promise<void> {
    return Promise.reject(new ApiError("UNAVAILABLE"));
  }
}

type StoredLinks = Record<string, ConnectorId[]>;

export class ConnectorLinks {
  private readonly linked = new Map<string, Set<ConnectorId>>();
  private readonly storePath: string | undefined;

  constructor(
    private readonly authorizer: ConnectorAuthorizer = new UnavailableConnectorAuthorizer(),
    storePath = process.env.CONNECTOR_LINK_STORE,
  ) {
    this.storePath = storePath?.trim() ? storePath : undefined;
    this.load();
  }

  list(accountId: string): ConnectorList {
    return connectorListSchema.parse({
      connectors: catalog.map((item) => ({
        ...item,
        scopes: [...item.scopes],
        status: this.status(accountId, item.id),
      })),
    });
  }

  async link(
    accountId: string,
    id: ConnectorId,
    consent: ConnectorConsent,
  ): Promise<ConnectorLink> {
    if (!consent.approved || consent.disclosure !== "connector-link-v1") {
      throw new ApiError("FORBIDDEN");
    }
    if (!this.authorizer.configured(id)) throw new ApiError("UNAVAILABLE");
    await this.authorizer.authorize(accountId, id);
    const current = this.linked.get(accountId) ?? new Set<ConnectorId>();
    current.add(id);
    this.linked.set(accountId, current);
    this.save();
    return this.require(accountId, id);
  }

  revoke(accountId: string, id: ConnectorId): ConnectorLink {
    this.linked.get(accountId)?.delete(id);
    this.save();
    return this.require(accountId, id);
  }

  skills(accountId: string): SkillList {
    const linked = this.linked.get(accountId) ?? new Set<ConnectorId>();
    const skills = linked.has("context7") ? [...skillsByConnector.context7] : [];
    return skillListSchema.parse({ skills });
  }

  private status(accountId: string, id: ConnectorId): ConnectorLink["status"] {
    if (this.linked.get(accountId)?.has(id)) return "linked";
    return this.authorizer.configured(id) ? "unlinked" : "unavailable";
  }

  private require(accountId: string, id: ConnectorId): ConnectorLink {
    const found = this.list(accountId).connectors.find((item) => item.id === id);
    if (!found) throw new ApiError("NOT_FOUND");
    return found;
  }

  private load() {
    if (!this.storePath) return;
    try {
      const parsed = JSON.parse(readFileSync(this.storePath, "utf8")) as StoredLinks;
      for (const [accountId, ids] of Object.entries(parsed)) {
        const current = new Set<ConnectorId>();
        for (const id of ids) {
          if (connectorIds.has(id)) current.add(id as ConnectorId);
        }
        if (current.size > 0) this.linked.set(accountId, current);
      }
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== "ENOENT") throw error;
    }
  }

  private save() {
    if (!this.storePath) return;
    const stored: StoredLinks = {};
    for (const [accountId, ids] of this.linked) {
      stored[accountId] = [...ids];
    }
    mkdirSync(dirname(this.storePath), { recursive: true });
    writeFileSync(this.storePath, `${JSON.stringify(stored)}\n`);
  }
}
