import { DocumentBuilder, SwaggerModule } from "@nestjs/swagger";
import { apiErrorSchema } from "@tallylane/contracts";
import { createApi } from "./bootstrap.js";
import { openApiSchema } from "./http/openapi-response.js";

const app = await createApi({
  API_ENV: "test",
  DATABASE_URL: "postgresql://synthetic:synthetic@127.0.0.1:1/tallylane_openapi",
});

try {
  await app.init();
  const specification = SwaggerModule.createDocument(
    app,
    new DocumentBuilder()
      .setTitle("Tallylane API")
      .setVersion("1.0.0")
      .setOpenAPIVersion("3.1.0")
      .addBearerAuth({ type: "http", scheme: "bearer" })
      .addBearerAuth(
        { type: "http", scheme: "bearer", description: "Read-only receipt scoped to one deletion" },
        "deletionReceipt",
      )
      .addBearerAuth(
        { type: "http", scheme: "bearer", description: "Separate staff session credential" },
        "staffSession",
      )
      .build(),
    { operationIdFactory: (_controller, method) => method },
  );
  specification.components ??= {};
  specification.components.schemas ??= {};
  specification.components.schemas.ApiError = openApiSchema(
    apiErrorSchema,
  ) as (typeof specification.components.schemas)[string];
  console.log(JSON.stringify(specification, null, 2));
} finally {
  await app.close();
}
