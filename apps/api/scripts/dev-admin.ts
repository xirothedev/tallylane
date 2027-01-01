// Runs the API on this machine with real Google admin sign-in.
// From apps/api: `ADMIN_EMAILS=<address> DATABASE_URL=<loopback database> bun run dev:admin`.
import { createApi } from "../src/bootstrap.js";

const { ADMIN_EMAILS, DATABASE_URL } = process.env;
if (!ADMIN_EMAILS) throw new Error("Set ADMIN_EMAILS to the Google address that may sign in");
if (!DATABASE_URL) throw new Error("Set DATABASE_URL to a migrated local database");
if (!["127.0.0.1", "localhost", "[::1]"].includes(new URL(DATABASE_URL).hostname)) {
  throw new Error("dev:admin only runs against a loopback database");
}

// The App's own web client, so this script and the App cannot drift apart.
const plist = await Bun.file(new URL("../../ios/Config/Info.plist", import.meta.url)).text();
const clientId = plist.match(/<key>GIDServerClientID<\/key>\s*<string>([^<]+)<\/string>/)?.[1];
if (!clientId) throw new Error("GIDServerClientID is missing from the App's Info.plist");

// The API is configured from these alone, so synthetic secrets from a shell or .env stay out.
// (ConnectorLinks still reads CONNECTOR_LINK_STORE from the process environment.)
const api = await createApi({
  API_ENV: "development",
  DATABASE_URL,
  GOOGLE_CLIENT_ID: clientId,
  ADMIN_EMAILS,
});
// Google allows http://localhost:3000. Browsers try ::1 first, which also works when
// another program already holds 127.0.0.1:3000.
await api.listen(3000, "::1");
console.log("Admin sign-in: http://localhost:3000/v1/admin/auth/google");
