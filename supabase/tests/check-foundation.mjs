// Optional isolated SQL check, not a Supabase Auth/Storage integration test.
// Pass a directory containing an externally installed @electric-sql/pglite package.
import { readFile, readdir } from 'node:fs/promises'
import { resolve, dirname } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const packageDir = process.argv[2]
if (!packageDir) throw new Error('Usage: node supabase/tests/check-foundation.mjs <pglite-package-directory>')
const { PGlite } = await import(pathToFileURL(resolve(packageDir, 'dist/index.js')).href)
const { btree_gist } = await import(pathToFileURL(resolve(packageDir, 'dist/contrib/btree_gist.js')).href)
const db = new PGlite({ extensions: { btree_gist } })
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')

try {
  // Minimal managed-schema stand-ins; no real users, keys, network or storage.
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users (id uuid primary key);
    create schema storage;
    grant usage on schema storage to service_role;
    create table storage.buckets (
      id text primary key, name text not null, public boolean not null,
      file_size_limit bigint, allowed_mime_types text[]
    );
    create table storage.objects (id uuid primary key, bucket_id text references storage.buckets(id));
  `)
  for (const name of (await readdir(resolve(root, 'migrations'))).filter(n => n.endsWith('.sql')).sort()) {
    await db.exec(await readFile(resolve(root, 'migrations', name), 'utf8'))
    console.log(`Applied ${name}`)
  }
  await db.exec(await readFile(resolve(root, 'seed.sql'), 'utf8'))
  await db.exec(await readFile(resolve(root, 'seed.sql'), 'utf8'))
  console.log('Seed replay passed')
  await db.exec(await readFile(resolve(root, 'tests/foundation.sql'), 'utf8'))
  console.log('Foundation SQL assertions passed (rolled back test fixtures)')
} finally {
  await db.close()
}
