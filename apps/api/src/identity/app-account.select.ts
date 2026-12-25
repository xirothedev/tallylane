import type { Models } from "../prisma/contract.d.js";

export const appAccountSelect = {
  identifier: ["id"] as const satisfies readonly (keyof Models.public_AppAccount)[],
  self: ["id"] as const satisfies readonly (keyof Models.public_AppAccount)[],
};
