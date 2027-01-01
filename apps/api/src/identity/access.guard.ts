import {
  Injectable,
  SetMetadata,
  createParamDecorator,
  applyDecorators,
  type CanActivate,
  type ExecutionContext,
} from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { NodeRequest } from "@nestjs/platform-node";
import { ApiExtension } from "@nestjs/swagger";
import type { db } from "../prisma/db.js";
type StaffPermission = typeof db.nativeEnums.public.StaffPermission.Value;
import { API_ROUTES, opaqueTokenSchema, staffTokenSchema } from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ServingState } from "../http/serving-state.js";
import { IdentityService, type SessionPrincipal } from "./identity.service.js";
import { StaffSessions, type StaffPrincipal } from "../staff/staff-sessions.js";

const QUERY_ALLOWED_ROUTES = new Set<string>([
  API_ROUTES.staffGoogleCallback,
  API_ROUTES.connectorGoogleCallback,
  API_ROUTES.diagnosticsAggregates,
  API_ROUTES.staffSupportQueue,
  API_ROUTES.adminIncidents,
  API_ROUTES.adminAuditEvents,
  API_ROUTES.syncFeed,
  API_ROUTES.transactionsFeed,
  API_ROUTES.accountData,
  API_ROUTES.accountDataFeed,
  API_ROUTES.manualTransactions,
]);

const anonymous = Symbol("anonymous");
export const Anonymous = () => SetMetadata(anonymous, true);
const staffOnly = Symbol("staffOnly");
export const StaffOnly = (permission?: StaffPermission) =>
  applyDecorators(
    SetMetadata(staffOnly, { permission }),
    ...(permission ? [ApiExtension("x-staff-permission", permission)] : []),
  );

type AuthenticatedRequest = NodeRequest & { session?: SessionPrincipal; staff?: StaffPrincipal };

export const CurrentSession = createParamDecorator(
  (_: unknown, context: ExecutionContext): SessionPrincipal => {
    const session = context.switchToHttp().getRequest<AuthenticatedRequest>().session;
    if (!session) throw new ApiError("UNAUTHORIZED");
    return session;
  },
);

export const CurrentStaff = createParamDecorator(
  (_: unknown, context: ExecutionContext): StaffPrincipal => {
    const staff = context.switchToHttp().getRequest<AuthenticatedRequest>().staff;
    if (!staff) throw new ApiError("UNAUTHORIZED");
    return staff;
  },
);

export function bearerCredential(authorization: string | undefined) {
  const token = opaqueTokenSchema.safeParse(authorization?.match(/^Bearer ([^ ]+)$/i)?.[1]);
  if (!token.success) throw new ApiError("UNAUTHORIZED");
  return token.data;
}

@Injectable()
export class AccessGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly identity: IdentityService,
    private readonly staff: StaffSessions,
    private readonly serving: ServingState,
  ) {}

  async canActivate(context: ExecutionContext) {
    const request = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const [path, query] = request.url?.split(/\?(.*)/s, 2) ?? [];
    if (path === API_ROUTES.health || path === API_ROUTES.ready) return true;
    if (!(await this.serving.readyForRequests())) throw new ApiError("UNAVAILABLE");
    if (request.method === "POST") {
      const mime = request.headers["content-type"]?.split(";", 1)[0]?.trim().toLowerCase();
      if (mime !== "application/json") throw new ApiError("UNSUPPORTED_MEDIA_TYPE");
    }
    if (!QUERY_ALLOWED_ROUTES.has(path ?? "") && new URLSearchParams(query).size > 0) {
      throw new ApiError("INVALID_REQUEST");
    }
    const staff = this.reflector.getAllAndOverride<{ permission?: StaffPermission }>(staffOnly, [
      context.getHandler(),
      context.getClass(),
    ]);
    if (staff) {
      const token = staffTokenSchema.safeParse(
        request.headers.authorization?.match(/^Bearer ([^ ]+)$/i)?.[1],
      );
      if (!token.success) throw new ApiError("UNAUTHORIZED");
      request.staff = await this.staff.authenticate(token.data, staff.permission);
      return true;
    }
    if (
      this.reflector.getAllAndOverride<boolean>(anonymous, [
        context.getHandler(),
        context.getClass(),
      ])
    ) {
      return true;
    }
    request.session = await this.identity.authenticate(
      bearerCredential(request.headers.authorization),
    );
    return true;
  }
}
