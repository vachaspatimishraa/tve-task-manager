import bcrypt from 'bcryptjs';
import { config } from '../config.js';
import { normalizeEmail, normalizePhone, nowIso } from '../utils/validators.js';
import { DbClient } from './client.js';

const DEFAULT_CATEGORIES = [
  'Sales',
  'Operations',
  'Accounts & Billing',
  'Inventory',
  'Dispatch & Logistics',
  'Procurement',
  'HR & Admin',
  'Client Support',
];

export interface SeedOptions {
  superAdminName?: string;
  superAdminEmail?: string;
  superAdminPhone?: string;
  superAdminPassword?: string;
}

/** Seeds the bootstrap Super Admin account and default Vinay Enterprises categories. */
export async function seedDefaults(db: DbClient, options: SeedOptions = {}): Promise<void> {
  const now = nowIso();
  const existingSuperAdmin = await db.queryOne<{ id: number }>(
    "SELECT id FROM users WHERE role = 'super_admin' LIMIT 1",
  );

  if (!existingSuperAdmin) {
    const email = normalizeEmail(options.superAdminEmail ?? config.superAdmin.email);
    const phone = normalizePhone(options.superAdminPhone ?? config.superAdmin.phone) ?? '+919999999999';
    const password = options.superAdminPassword ?? config.superAdmin.password;
    const name = options.superAdminName ?? config.superAdmin.name;
    const passwordHash = bcrypt.hashSync(password, 10);

    await db.execute(
      `
      INSERT INTO users (
        name, email, phone, password_hash, auth_provider, role, department,
        can_add_task, can_assign_task, email_verified, phone_verified,
        is_active, must_change_password, created_at, updated_at
      ) VALUES (?, ?, ?, ?, 'local', 'super_admin', 'Executive', 1, 1, 1, 1, 1, 1, ?, ?)
      `,
      name,
      email,
      phone,
      passwordHash,
      now,
      now,
    );
  }

  for (const catName of DEFAULT_CATEGORIES) {
    await db.execute(
      `
      INSERT INTO categories (name, is_default, created_at)
      VALUES (?, 1, ?)
      ON CONFLICT DO NOTHING
      `,
      catName,
      now,
    );
  }
}
