import {
  PostgresDbClient,
  SqliteDbClient,
  type DatabaseSslMode,
  type DbClient,
} from './client.js';

export type { DbClient, DatabaseSslMode, ExecuteResult, SqlParam } from './client.js';
export { PostgresDbClient, SqliteDbClient } from './client.js';

/** Opens a PostgreSQL (Neon) pool when `databaseUrl` is set, otherwise SQLite. */
export function createDbClient(options: {
  databaseUrl?: string;
  databaseSsl?: DatabaseSslMode;
  dbPath?: string;
}): DbClient {
  if (options.databaseUrl) {
    return PostgresDbClient.fromUrl(options.databaseUrl, options.databaseSsl ?? 'auto');
  }
  return new SqliteDbClient(options.dbPath ?? ':memory:');
}

export function openDatabase(dbPath: string): SqliteDbClient {
  return new SqliteDbClient(dbPath);
}
