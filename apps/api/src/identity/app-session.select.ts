import type { Prisma } from "@prisma/client";

export const appSessionSelect = {
  refresh: { id: true, refreshExpiresAt: true },
  principal: { id: true, accountId: true },
} satisfies Record<string, Prisma.AppSessionSelect>;
