import type { Models } from "../prisma/contract.d.js";

export const signInIdentitySelect = {
  accountBinding: [
    "accountId",
    "id",
  ] as const satisfies readonly (keyof Models.public_SignInIdentity)[],
  summary: [
    "id",
    "provider",
    "original",
  ] as const satisfies readonly (keyof Models.public_SignInIdentity)[],
};
