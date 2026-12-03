import mysql from 'mysql2/promise';

// The e2e copy of the shop DB ("mysql" on the internal network). Read-mostly:
// specs assert on what the shop wrote; only global setup writes.
let pool: mysql.Pool | undefined;

function db(): mysql.Pool {
  pool ??= mysql.createPool({
    host: 'mysql',
    user: 'root',
    password: process.env.E2E_DB_PASSWORD,
    database: process.env.E2E_DB_NAME ?? 'prestashop',
    connectionLimit: 2,
  });
  return pool;
}

export async function rows<T>(sql: string, params: unknown[] = []): Promise<T[]> {
  const [result] = await db().query(sql, params);
  return result as T[];
}

export async function one<T>(sql: string, params: unknown[] = []): Promise<T> {
  const [first] = await rows<T>(sql, params);
  if (first === undefined) throw new Error(`no row for: ${sql}`);
  return first;
}

export async function closeDb(): Promise<void> {
  await pool?.end();
  pool = undefined;
}
