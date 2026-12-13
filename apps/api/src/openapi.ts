import { createApi } from "./bootstrap.js";
import { createOpenApiDocument } from "./http/swagger.js";

const app = await createApi({
  API_ENV: "test",
  DATABASE_URL: "postgresql://synthetic:synthetic@127.0.0.1:1/tallylane_openapi",
});

try {
  await app.init();
  console.log(JSON.stringify(createOpenApiDocument(app), null, 2));
} finally {
  await app.close();
}
