import type { Prisma } from "../generated/prisma/client.js";

export const signInIdentitySelect = {
  accountBinding: { accountId: true, id: true },
  summary: { id: true, provider: true, original: true },
} satisfies Record<string, Prisma.SignInIdentitySelect>;
