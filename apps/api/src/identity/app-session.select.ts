import type { Prisma } from "../generated/prisma/client.js";

export const appSessionSelect = {
  refresh: { id: true, refreshExpiresAt: true },
  principal: { id: true, accountId: true },
} satisfies Record<string, Prisma.AppSessionSelect>;
