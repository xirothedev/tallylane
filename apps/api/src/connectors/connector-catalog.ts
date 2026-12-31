import type { ConnectorId, ConnectorLink } from "@tallylane/contracts";

export const connectorCatalog = [
  { id: "google-drive", kind: "google", scopes: ["drive.readonly"] },
  { id: "google-calendar", kind: "google", scopes: ["calendar.readonly"] },
  { id: "context7", kind: "mcp", scopes: ["docs.read"] },
] as const satisfies readonly Omit<ConnectorLink, "status">[];

export const connectorIds = new Set<ConnectorId>(connectorCatalog.map((item) => item.id));

export const googleConnectorScopeUrls = {
  "google-drive": "https://www.googleapis.com/auth/drive.readonly",
  "google-calendar": "https://www.googleapis.com/auth/calendar.readonly",
} as const satisfies Record<Extract<ConnectorId, "google-drive" | "google-calendar">, string>;

export type GoogleConnectorId = keyof typeof googleConnectorScopeUrls;

export function isGoogleConnectorId(id: ConnectorId): id is GoogleConnectorId {
  return id in googleConnectorScopeUrls;
}

export function isConnectorId(value: string): value is ConnectorId {
  return connectorIds.has(value as ConnectorId);
}
