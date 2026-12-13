import type { Prisma } from "@prisma/client";

export const signInIdentitySelect = {
  accountBinding: { accountId: true },
  summary: { provider: true, original: true },
} satisfies Record<string, Prisma.SignInIdentitySelect>;
