import type { INestApplication } from "@nestjs/common";
import { DocumentBuilder, SwaggerModule } from "@nestjs/swagger";
import { apiErrorSchema } from "@tallylane/contracts";
import { createHash, timingSafeEqual } from "node:crypto";
import { accessSync } from "node:fs";
import type { IncomingMessage, ServerResponse } from "node:http";
import { createRequire } from "node:module";
import { openApiSchema } from "./openapi-response.js";

const require = createRequire(import.meta.url);

export function createOpenApiDocument(app: INestApplication) {
  const specification = SwaggerModule.createDocument(
    app,
    new DocumentBuilder()
      .setTitle("Tallylane API")
      .setVersion("1.0.0")
      .setOpenAPIVersion("3.1.0")
      .addServer("/", "Current API environment")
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
  return specification;
}

export function configureSwagger(app: INestApplication, secret: string) {
  // Verify the default Nest Swagger assets and make their paths visible to serverless file tracing.
  accessSync(require.resolve("swagger-ui-dist/swagger-ui.css"));
  accessSync(require.resolve("swagger-ui-dist/swagger-ui-bundle.js"));
  accessSync(require.resolve("swagger-ui-dist/swagger-ui-standalone-preset.js"));
  accessSync(require.resolve("swagger-ui-dist/favicon-16x16.png"));
  accessSync(require.resolve("swagger-ui-dist/favicon-32x32.png"));
  const expected = createHash("sha256").update(`swagger:${secret}`).digest();
  app.use("/docs", (request: IncomingMessage, response: ServerResponse, next: () => void) => {
    response.setHeader("Cache-Control", "no-store");
    response.setHeader("X-Content-Type-Options", "nosniff");
    response.setHeader("X-Robots-Tag", "noindex, nofollow");
    response.setHeader("Referrer-Policy", "no-referrer");
    const credential = request.headers.authorization?.match(/^Basic ([A-Za-z0-9+/]+={0,2})$/i)?.[1];
    if (credential) {
      const actual = createHash("sha256").update(Buffer.from(credential, "base64")).digest();
      if (timingSafeEqual(expected, actual)) return next();
    }
    response.statusCode = 401;
    response.setHeader(
      "WWW-Authenticate",
      'Basic realm="Tallylane API documentation", charset="UTF-8"',
    );
    response.end();
  });
  SwaggerModule.setup("/docs", app, () => createOpenApiDocument(app), {
    raw: ["json", "yaml"],
    jsonDocumentUrl: "/docs/openapi.json",
    yamlDocumentUrl: "/docs/openapi.yaml",
    customSiteTitle: "Tallylane API",
    swaggerOptions: {
      filter: true,
      docExpansion: "list",
      tryItOutEnabled: true,
      persistAuthorization: false,
      validatorUrl: null,
    },
  });
}
