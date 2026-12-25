import type { Models } from "../prisma/contract.d.js";

export const appSessionSelect = {
  refresh: [
    "id",
    "refreshExpiresAt",
  ] as const satisfies readonly (keyof Models.public_AppSession)[],
  principal: ["id", "accountId"] as const satisfies readonly (keyof Models.public_AppSession)[],
};
