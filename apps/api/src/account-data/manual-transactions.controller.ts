import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  Headers,
  HttpCode,
  Param,
  Put,
  Query,
} from "@nestjs/common";
import { ApiBearerAuth, ApiHeader, ApiParam, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  accountDataDeleteHeadersSchema,
  manualTransactionListQuerySchema,
  manualTransactionListSchema,
  manualTransactionRouteSchema,
  manualTransactionSchema,
  manualTransactionWriteSchema,
  type ManualTransactionListQuery,
  type ManualTransactionRoute,
  type ManualTransactionWrite,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { ManualTransactionsService } from "./manual-transactions.service.js";

@Controller()
@ApiTags("Manual transactions")
@ApiBearerAuth()
export class ManualTransactionsController {
  constructor(private readonly transactions: ManualTransactionsService) {}

  @Get(API_ROUTES.manualTransactions)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "cursor", required: false, schema: { type: "string", format: "uuid" } })
  @ApiQuery({
    name: "limit",
    required: false,
    schema: { type: "integer", minimum: 1, maximum: 100 },
  })
  @ApiResult(200, "Entries typed by this account", manualTransactionListSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  list(
    @CurrentSession() session: SessionPrincipal,
    @Query({ schema: manualTransactionListQuerySchema }) query: ManualTransactionListQuery,
  ) {
    return this.transactions.list(session, query);
  }

  @Put(API_ROUTES.manualTransaction)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(manualTransactionWriteSchema)
  @ApiResult(200, "Entry created or replaced", manualTransactionSchema, true)
  @ApiFailures(400, 401, 403, 404, 409, 413, 415, 429, 500, 503)
  write(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: manualTransactionRouteSchema }) route: ManualTransactionRoute,
    @Body({ schema: manualTransactionWriteSchema }) input: ManualTransactionWrite,
  ) {
    return this.transactions.write(session, route.id, input);
  }

  @Delete(API_ROUTES.manualTransaction)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiHeader({ name: "X-Base-Revision", required: true })
  @ApiResult(204, "Entry and its history erased", undefined, true)
  @ApiFailures(400, 401, 409, 429, 500, 503)
  async remove(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: manualTransactionRouteSchema }) route: ManualTransactionRoute,
    @Headers() headers: Record<string, string | string[] | undefined>,
  ) {
    const parsed = accountDataDeleteHeadersSchema.safeParse(headers);
    if (!parsed.success) throw new ApiError("INVALID_REQUEST");
    await this.transactions.remove(session, route.id, parsed.data["x-base-revision"]);
  }
}
