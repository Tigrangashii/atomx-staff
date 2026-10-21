// Read-only snapshot. Secrets and row contents never go to stdout.
import { createClient } from "@supabase/supabase-js";
import { mkdir, writeFile, readFile } from "node:fs/promises";
import { resolve, join } from "node:path";
import { createHash } from "node:crypto";
for (const file of [".env", ".env.local"]) {
  try {
    process.loadEnvFile(file);
  } catch (e) {
    if (e.code !== "ENOENT") throw e;
  }
}
const url = process.env.NUXT_PUBLIC_SUPABASE_URL;
if (new URL(url).hostname !== "nfoutdgkalussaycfmws.supabase.co")
  throw new Error("Wrong project: backup is restricted to AtomX Staff.");
const client = createClient(url, process.env.NUXT_SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const destination = resolve(
  ".data",
  "backups",
  new Date().toISOString().replace(/[:.]/g, "-"),
);
await mkdir(destination, { recursive: true });
const tables = [
  "profiles",
  "departments",
  "company_settings",
  "projects",
  "project_assignments",
  "project_folders",
  "project_files",
  "company_documents",
  "official_holidays",
  "leave_requests",
  "daily_reports",
  "attendance",
  "notifications",
  "email_logs",
];
const manifest = {
  project: "nfoutdgkalussaycfmws",
  created_at: new Date().toISOString(),
  kind: "Data API snapshot (not a PostgreSQL/schema/Auth backup)",
  tables: {},
  files: [],
};
for (const table of tables) {
  let all = [],
    page;
  do {
    const { data, error } = await client
      .from(table)
      .select("*")
      .order("id")
      .range(all.length, all.length + 499);
    if (error) {
      if (table === "project_assignments") {
        const r = await client
          .from(table)
          .select("*")
          .order("project_id")
          .order("user_id")
          .range(all.length, all.length + 499);
        if (r.error) throw r.error;
        page = r.data;
      } else throw error;
    } else page = data;
    all.push(...page);
  } while (page.length === 500);
  const content = JSON.stringify(all, null, 2);
  await writeFile(join(destination, `${table}.json`), content, { mode: 0o600 });
  manifest.tables[table] = {
    rows: all.length,
    sha256: createHash("sha256").update(content).digest("hex"),
  };
  console.log(`${table}: ${all.length}`);
}
const { data: buckets, error: bucketError } =
  await client.storage.listBuckets();
if (bucketError) throw bucketError;
await writeFile(
  join(destination, "buckets.json"),
  JSON.stringify(buckets, null, 2),
  { mode: 0o600 },
);
if (process.argv.includes("--include-storage")) {
  async function visit(bucket, prefix = "") {
    for (let offset = 0; ; offset += 100) {
      const { data, error } = await client.storage.from(bucket).list(prefix, {
        limit: 100,
        offset,
        sortBy: { column: "name", order: "asc" },
      });
      if (error) throw error;
      for (const entry of data) {
        const path = prefix ? `${prefix}/${entry.name}` : entry.name;
        if (!entry.id) {
          await visit(bucket, path);
          continue;
        }
        const { data: blob, error: downloadError } = await client.storage
          .from(bucket)
          .download(path);
        if (downloadError) throw downloadError;
        const buffer = Buffer.from(await blob.arrayBuffer());
        const safeKey = createHash("sha256")
          .update(`${bucket}/${path}`)
          .digest("hex");
        await mkdir(join(destination, "storage"), { recursive: true });
        await writeFile(join(destination, "storage", safeKey), buffer, {
          mode: 0o600,
        });
        manifest.files.push({
          bucket,
          path,
          local: safeKey,
          sha256: createHash("sha256").update(buffer).digest("hex"),
        });
      }
      if (data.length < 100) break;
    }
  }
  for (const bucket of buckets) await visit(bucket.id);
}
await writeFile(
  join(destination, "manifest.json"),
  JSON.stringify(manifest, null, 2),
  { mode: 0o600 },
);
console.log(
  `Snapshot saved: ${destination}; storage objects: ${manifest.files.length}`,
);
