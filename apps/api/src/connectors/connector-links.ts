import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import {
  connectorListSchema,
  skillListSchema,
  type ConnectorAuthorization,
  type ConnectorConsent,
  type ConnectorId,
  type ConnectorLink,
  type ConnectorList,
  type SkillList,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import {
  UnavailableConnectorAuthorizer,
  type ConnectorAuthorizer,
} from "./connector-authorizer.js";
import { connectorCatalog, connectorIds, isConnectorId } from "./connector-catalog.js";

export { UnavailableConnectorAuthorizer };
export type { ConnectorAuthorizer };

const skillsByConnector = {
  context7: [{ id: "context7-docs", connectorId: "context7", title: "Context7 docs" }],
} as const;

type StoredLinks = Record<string, ConnectorId[]>;

export class ConnectorLinks {
  private readonly linked = new Map<string, Set<ConnectorId>>();
  private readonly storePath: string | undefined;

  constructor(
    private readonly authorizer: ConnectorAuthorizer = new UnavailableConnectorAuthorizer(),
    storePath?: string,
  ) {
    this.storePath = storePath?.trim() ? storePath : undefined;
    this.load();
  }

  list(accountId: string): ConnectorList {
    return connectorListSchema.parse({
      connectors: connectorCatalog.map((item) => ({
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
    this.requireConsent(consent);
    if (!this.authorizer.configured(id)) throw new ApiError("UNAVAILABLE");
    await this.authorizer.authorize(accountId, id);
    this.markLinked(accountId, id);
    return this.require(accountId, id);
  }

  async beginAuthorization(
    accountId: string,
    id: ConnectorId,
    consent: ConnectorConsent,
  ): Promise<ConnectorAuthorization> {
    this.requireConsent(consent);
    if (!this.authorizer.configured(id) || !this.authorizer.beginAuthorization) {
      throw new ApiError("UNAVAILABLE");
    }
    return this.authorizer.beginAuthorization(accountId, id);
  }

  async completeAuthorization(
    state: string,
    code: string,
    scope: string | undefined,
  ): Promise<ConnectorLink> {
    if (!this.authorizer.completeAuthorization) throw new ApiError("UNAVAILABLE");
    const completed = await this.authorizer.completeAuthorization(state, code, scope);
    if (!isConnectorId(completed.id)) throw new ApiError("UNAVAILABLE");
    this.markLinked(completed.accountId, completed.id);
    return this.require(completed.accountId, completed.id);
  }

  async revoke(accountId: string, id: ConnectorId): Promise<ConnectorLink> {
    if (this.authorizer.revoke) await this.authorizer.revoke(accountId, id);
    this.linked.get(accountId)?.delete(id);
    this.save();
    return this.require(accountId, id);
  }

  /** Removes every link and stored credential of an account that is being deleted. */
  async forget(accountId: string) {
    const results = await Promise.allSettled(
      [...connectorIds].map(async (id) => {
        if (this.authorizer.forget) await this.authorizer.forget(accountId, id);
        else await this.authorizer.revoke?.(accountId, id);
      }),
    );
    if (this.linked.delete(accountId)) this.save();
    // Every connector has been tried; a failure makes the deletion step run again.
    const failed = results.find((result) => result.status === "rejected");
    if (failed) throw failed.reason;
  }

  skills(accountId: string): SkillList {
    const linked = this.hasLink(accountId, "context7");
    const skills = linked ? [...skillsByConnector.context7] : [];
    return skillListSchema.parse({ skills });
  }

  private requireConsent(consent: ConnectorConsent) {
    if (!consent.approved || consent.disclosure !== "connector-link-v1") {
      throw new ApiError("FORBIDDEN");
    }
  }

  private markLinked(accountId: string, id: ConnectorId) {
    const current = this.linked.get(accountId) ?? new Set<ConnectorId>();
    current.add(id);
    this.linked.set(accountId, current);
    this.save();
  }

  private hasLink(accountId: string, id: ConnectorId): boolean {
    if (!this.linked.get(accountId)?.has(id)) return false;
    if (!this.authorizer.configured(id)) return false;
    return !this.authorizer.hasCredential || this.authorizer.hasCredential(accountId, id);
  }

  private status(accountId: string, id: ConnectorId): ConnectorLink["status"] {
    if (this.hasLink(accountId, id)) return "linked";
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
    } catch {
      return;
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
