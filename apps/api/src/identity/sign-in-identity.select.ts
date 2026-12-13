import type { Prisma } from "@prisma/client";

export const signInIdentitySelect = {
  accountBinding: { accountId: true, id: true },
  summary: { id: true, provider: true, original: true },
} satisfies Record<string, Prisma.SignInIdentitySelect>;
