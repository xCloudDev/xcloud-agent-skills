// Fixture only: patterns a Replit-generated app often contains.
const sidecar = "http://127.0.0.1:1106";
const dir = process.env.PRIVATE_OBJECT_DIR;
const base = `https://${process.env.REPLIT_DOMAINS!.split(",")[0]}`;
const issuer = new URL(process.env.ISSUER_URL ?? "https://replit.com/oidc");
const client = process.env.REPL_ID;
const kv = process.env.REPLIT_DB_URL;
