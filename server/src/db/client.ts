import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync, SQLInputValue } from 'node:sqlite';
import pg from 'pg';

const { Pool } = pg;

export type SqlParam = string | number | bigint | Uint8Array | null;
export type DatabaseSslMode = 'auto' | 'true' | 'false' | 'no-verify';

export interface ExecuteResult {
  lastInsertRowid: number;
  changes: number;
}

/** Unified async database interface supporting both PostgreSQL (Neon) and SQLite (local/test). */
export interface DbClient {
  readonly dialect: 'sqlite' | 'postgres';
  queryOne<T>(sql: string, ...params: SqlParam[]): Promise<T | undefined>;
  queryAll<T>(sql: string, ...params: SqlParam[]): Promise<T[]>;
  execute(sql: string, ...params: SqlParam[]): Promise<ExecuteResult>;
  exec(sql: string): Promise<void>;
  transaction<T>(fn: (tx: DbClient) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

/** Converts `?` placeholders outside single-quoted SQL literals to `$1, $2, ...`. */
export function convertPlaceholdersToPostgres(sql: string): string {
  let out = '';
  let paramIndex = 0;
  let inSingleQuote = false;
  for (let i = 0; i < sql.length; i += 1) {
    const ch = sql[i];
    if (ch === "'") {
      if (inSingleQuote && sql[i + 1] === "'") {
        out += "''";
        i += 1;
        continue;
      }
      inSingleQuote = !inSingleQuote;
      out += ch;
      continue;
    }
    if (ch === '?' && !inSingleQuote) {
      paramIndex += 1;
      out += `$${paramIndex}`;
      continue;
    }
    out += ch;
  }
  return out;
}

const LOCAL_PG_HOSTS = new Set(['localhost', '127.0.0.1', '::1', 'postgres', 'db']);

function shouldEnableSsl(databaseUrl: string): boolean {
  try {
    const parsed = new URL(databaseUrl);
    if (LOCAL_PG_HOSTS.has(parsed.hostname.toLowerCase())) {
      return false;
    }
    const sslMode = parsed.searchParams.get('sslmode')?.toLowerCase();
    if (sslMode === 'verify-full' || sslMode === 'verify-ca' || sslMode === 'disable') {
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

export class SqliteDbClient implements DbClient {
  readonly dialect = 'sqlite' as const;
  private readonly db: DatabaseSync;

  constructor(dbOrPath: DatabaseSync | string) {
    if (typeof dbOrPath === 'string') {
      if (dbOrPath !== ':memory:') {
        fs.mkdirSync(path.dirname(dbOrPath), { recursive: true });
      }
      const db = new DatabaseSync(dbOrPath);
      db.exec('PRAGMA foreign_keys = ON;');
      db.exec('PRAGMA busy_timeout = 5000;');
      if (dbOrPath !== ':memory:') {
        db.exec('PRAGMA journal_mode = WAL;');
        db.exec('PRAGMA synchronous = NORMAL;');
        db.exec('PRAGMA temp_store = MEMORY;');
      }
      this.db = db;
    } else {
      this.db = dbOrPath;
    }
  }

  get raw(): DatabaseSync {
    return this.db;
  }

  async queryOne<T>(sql: string, ...params: SqlParam[]): Promise<T | undefined> {
    return this.db.prepare(sql).get(...(params as SQLInputValue[])) as unknown as T | undefined;
  }

  async queryAll<T>(sql: string, ...params: SqlParam[]): Promise<T[]> {
    return this.db.prepare(sql).all(...(params as SQLInputValue[])) as unknown as T[];
  }

  async execute(sql: string, ...params: SqlParam[]): Promise<ExecuteResult> {
    const res = this.db.prepare(sql).run(...(params as SQLInputValue[]));
    return {
      lastInsertRowid: Number(res.lastInsertRowid ?? 0),
      changes: Number(res.changes ?? 0),
    };
  }

  async exec(sql: string): Promise<void> {
    this.db.exec(sql);
  }

  async transaction<T>(fn: (tx: DbClient) => Promise<T>): Promise<T> {
    this.db.exec('BEGIN');
    try {
      const result = await fn(this);
      this.db.exec('COMMIT');
      return result;
    } catch (err) {
      try {
        this.db.exec('ROLLBACK');
      } catch {
        // Ignore rollback errors.
      }
      throw err;
    }
  }

  async close(): Promise<void> {
    try {
      this.db.exec('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch {
      // Ignore for :memory: or already closed DB.
    }
    this.db.close();
  }
}

type PgQueryable = pg.Pool | pg.PoolClient;

export class PostgresDbClient implements DbClient {
  readonly dialect = 'postgres' as const;
  private readonly queryable: PgQueryable;
  private readonly pool?: pg.Pool;

  constructor(queryable: PgQueryable, pool?: pg.Pool) {
    this.queryable = queryable;
    this.pool = pool;
  }

  static fromUrl(databaseUrl: string, sslMode: DatabaseSslMode = 'auto'): PostgresDbClient {
    const enableStrictSsl =
      sslMode === 'true' || (sslMode === 'auto' && shouldEnableSsl(databaseUrl));
    const enableNoVerifySsl = sslMode === 'no-verify';

    const pool = new Pool({
      connectionString: databaseUrl,
      ...(enableStrictSsl
        ? { ssl: { rejectUnauthorized: true } }
        : enableNoVerifySsl
          ? { ssl: { rejectUnauthorized: false } }
          : {}),
      max: 10,
      idleTimeoutMillis: 30_000,
      connectionTimeoutMillis: 15_000,
    });

    pool.on('error', (err) => {
      console.warn('PostgreSQL idle client error:', err instanceof Error ? err.message : err);
    });

    return new PostgresDbClient(pool, pool);
  }

  async queryOne<T>(sql: string, ...params: SqlParam[]): Promise<T | undefined> {
    const pgSql = convertPlaceholdersToPostgres(sql);
    const res = await this.queryable.query(pgSql, params);
    return res.rows[0] as T | undefined;
  }

  async queryAll<T>(sql: string, ...params: SqlParam[]): Promise<T[]> {
    const pgSql = convertPlaceholdersToPostgres(sql);
    const res = await this.queryable.query(pgSql, params);
    return res.rows as T[];
  }

  async execute(sql: string, ...params: SqlParam[]): Promise<ExecuteResult> {
    const trimmed = sql.trim();
    const isInsert = /^insert\s+/i.test(trimmed);
    const hasReturning = /\breturning\b/i.test(trimmed);
    const withReturning = isInsert && !hasReturning ? `${trimmed} RETURNING id` : trimmed;
    const pgSql = convertPlaceholdersToPostgres(withReturning);
    const res = await this.queryable.query(pgSql, params);
    const firstRow = res.rows[0] as { id?: number | string } | undefined;
    return {
      lastInsertRowid: firstRow?.id !== undefined ? Number(firstRow.id) : 0,
      changes: res.rowCount ?? 0,
    };
  }

  async exec(sql: string): Promise<void> {
    await this.queryable.query(sql);
  }

  async transaction<T>(fn: (tx: DbClient) => Promise<T>): Promise<T> {
    if (!this.pool) {
      return fn(this);
    }
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const txClient = new PostgresDbClient(client);
      const result = await fn(txClient);
      await client.query('COMMIT');
      return result;
    } catch (err) {
      try {
        await client.query('ROLLBACK');
      } catch {
        // Ignore rollback errors.
      }
      throw err;
    } finally {
      client.release();
    }
  }

  async close(): Promise<void> {
    if (this.pool) {
      await this.pool.end();
    }
  }
}
