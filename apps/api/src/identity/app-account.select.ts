import type { Prisma } from "@prisma/client";
import { signInIdentitySelect } from "./sign-in-identity.select.js";

export const appAccountSelect = {
  identifier: { id: true },
  self: {
    id: true,
    identities: { select: signInIdentitySelect.summary, orderBy: { provider: "asc" } },
  },
} satisfies Record<string, Prisma.AppAccountSelect>;
