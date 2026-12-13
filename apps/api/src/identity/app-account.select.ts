import type { Prisma } from "../generated/prisma/client.js";
import { signInIdentitySelect } from "./sign-in-identity.select.js";

export const appAccountSelect = {
  identifier: { id: true },
  self: {
    id: true,
    identities: { select: signInIdentitySelect.summary, orderBy: { provider: "asc" } },
  },
} satisfies Record<string, Prisma.AppAccountSelect>;
