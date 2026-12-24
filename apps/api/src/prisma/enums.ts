import { db } from "./db.js";

export const AuthIntent = db.nativeEnums.public.AuthIntent.members;
export type AuthIntent = (typeof db.nativeEnums.public.AuthIntent.names)[number];

export const DeletionStepKind = db.nativeEnums.public.DeletionStepKind.members;
export type DeletionStepKind = (typeof db.nativeEnums.public.DeletionStepKind.names)[number];

export const DeletionStepState = db.nativeEnums.public.DeletionStepState.members;
export type DeletionStepState = (typeof db.nativeEnums.public.DeletionStepState.names)[number];

export const LinkStatus = db.nativeEnums.public.LinkStatus.members;
export type LinkStatus = (typeof db.nativeEnums.public.LinkStatus.names)[number];

export const ProtectedIntent = db.nativeEnums.public.ProtectedIntent.members;
export type ProtectedIntent = (typeof db.nativeEnums.public.ProtectedIntent.names)[number];

export const Provider = db.nativeEnums.public.Provider.members;
export type Provider = (typeof db.nativeEnums.public.Provider.names)[number];

export const StaffAuditPurpose = db.nativeEnums.public.StaffAuditPurpose.members;
export type StaffAuditPurpose = (typeof db.nativeEnums.public.StaffAuditPurpose.names)[number];

export const StaffPermission = db.nativeEnums.public.StaffPermission.members;
export type StaffPermission = (typeof db.nativeEnums.public.StaffPermission.names)[number];

export const StaffReadOutcome = db.nativeEnums.public.StaffReadOutcome.members;
export type StaffReadOutcome = (typeof db.nativeEnums.public.StaffReadOutcome.names)[number];

export const SupportRequestStatus = db.nativeEnums.public.SupportRequestStatus.members;
export type SupportRequestStatus =
  (typeof db.nativeEnums.public.SupportRequestStatus.names)[number];
