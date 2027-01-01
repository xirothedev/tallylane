import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  Headers,
  HttpCode,
  Param,
  Post,
  Put,
  Query,
} from "@nestjs/common";
import { ApiBearerAuth, ApiHeader, ApiParam, ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  accountDataCreateSchema,
  accountDataDeleteHeadersSchema,
  accountDataFeedQuerySchema,
  accountDataFeedSchema,
  accountDataListQuerySchema,
  accountDataRecordListSchema,
  accountDataRecordRouteSchema,
  accountDataRecordSchema,
  accountDataUpdateSchema,
  type AccountDataCreate,
  type AccountDataFeedQuery,
  type AccountDataListQuery,
  type AccountDataRecordRoute,
  type AccountDataUpdate,
} from "@tallylane/contracts";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiRequestBody, ApiResult } from "../http/openapi-response.js";
import { CurrentSession } from "../identity/access.guard.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { AccountDataService } from "./account-data.service.js";

@Controller()
@ApiTags("Account data")
@ApiBearerAuth()
export class AccountDataController {
  constructor(private readonly accountData: AccountDataService) {}

  @Get(API_ROUTES.accountData)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "kind", required: false, schema: { type: "string" } })
  @ApiQuery({ name: "cursor", required: false, schema: { type: "string", format: "uuid" } })
  @ApiQuery({
    name: "limit",
    required: false,
    schema: { type: "integer", minimum: 1, maximum: 100 },
  })
  @ApiResult(200, "Active account-scoped records", accountDataRecordListSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  list(
    @CurrentSession() session: SessionPrincipal,
    @Query({ schema: accountDataListQuerySchema }) query: AccountDataListQuery,
  ) {
    return this.accountData.list(session, query);
  }

  @Get(API_ROUTES.accountDataFeed)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "cursor", required: false, schema: { type: "string" } })
  @ApiQuery({ name: "kind", required: false, schema: { type: "string" } })
  @ApiQuery({
    name: "limit",
    required: false,
    schema: { type: "integer", minimum: 1, maximum: 100 },
  })
  @ApiResult(200, "Account-scoped record changes", accountDataFeedSchema, true)
  @ApiFailures(400, 401, 429, 500, 503)
  feed(
    @CurrentSession() session: SessionPrincipal,
    @Query({ schema: accountDataFeedQuerySchema }) query: AccountDataFeedQuery,
  ) {
    return this.accountData.feed(session, query);
  }

  @Post(API_ROUTES.accountData)
  @HttpCode(201)
  @Header("Cache-Control", "no-store")
  @ApiRequestBody(accountDataCreateSchema)
  @ApiResult(201, "Account record created", accountDataRecordSchema, true)
  @ApiFailures(400, 401, 403, 413, 415, 429, 500, 503)
  create(
    @CurrentSession() session: SessionPrincipal,
    @Body({ schema: accountDataCreateSchema }) input: AccountDataCreate,
  ) {
    return this.accountData.create(session, input);
  }

  @Get(API_ROUTES.accountDataRecord)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "kind", schema: { type: "string" } })
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiResult(200, "Account record", accountDataRecordSchema, true)
  @ApiFailures(400, 401, 404, 429, 500, 503)
  get(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: accountDataRecordRouteSchema }) record: AccountDataRecordRoute,
  ) {
    return this.accountData.get(session, record.kind, record.id);
  }

  @Put(API_ROUTES.accountDataRecord)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "kind", schema: { type: "string" } })
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiRequestBody(accountDataUpdateSchema)
  @ApiResult(200, "Account record updated", accountDataRecordSchema, true)
  @ApiFailures(400, 401, 403, 404, 409, 413, 415, 429, 500, 503)
  update(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: accountDataRecordRouteSchema }) record: AccountDataRecordRoute,
    @Body({ schema: accountDataUpdateSchema }) input: AccountDataUpdate,
  ) {
    return this.accountData.update(session, record.kind, record.id, input);
  }

  @Delete(API_ROUTES.accountDataRecord)
  @HttpCode(204)
  @Header("Cache-Control", "no-store")
  @ApiParam({ name: "kind", schema: { type: "string" } })
  @ApiParam({ name: "id", schema: { type: "string", format: "uuid" } })
  @ApiHeader({ name: "X-Base-Revision", required: true })
  @ApiResult(204, "Account record deleted", undefined, true)
  @ApiFailures(400, 401, 404, 409, 429, 500, 503)
  async remove(
    @CurrentSession() session: SessionPrincipal,
    @Param({ schema: accountDataRecordRouteSchema }) record: AccountDataRecordRoute,
    @Headers() headers: Record<string, string | string[] | undefined>,
  ) {
    const parsed = accountDataDeleteHeadersSchema.safeParse(headers);
    if (!parsed.success) throw new ApiError("INVALID_REQUEST");
    await this.accountData.remove(session, record.kind, record.id, parsed.data["x-base-revision"]);
  }
}
