import bcrypt from 'bcryptjs';
import { DatabaseSync } from 'node:sqlite';
import { config } from '../config.js';
import { normalizeEmail, normalizePhone, nowIso } from '../utils/validators.js';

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
export function seedDefaults(db: DatabaseSync, options: SeedOptions = {}): void {
  const now = nowIso();
  const existingSuperAdmin = db
    .prepare("SELECT id FROM users WHERE role = 'super_admin' LIMIT 1")
    .get() as { id: number } | undefined;

  if (!existingSuperAdmin) {
    const email = normalizeEmail(options.superAdminEmail ?? config.superAdmin.email);
    const phone = normalizePhone(options.superAdminPhone ?? config.superAdmin.phone) ?? '+919999999999';
    const password = options.superAdminPassword ?? config.superAdmin.password;
    const name = options.superAdminName ?? config.superAdmin.name;
    const passwordHash = bcrypt.hashSync(password, 10);

    db.prepare(`
      INSERT INTO users (
        name, email, phone, password_hash, auth_provider, role, department,
        can_add_task, can_assign_task, email_verified, phone_verified,
        is_active, must_change_password, created_at, updated_at
      ) VALUES (?, ?, ?, ?, 'local', 'super_admin', 'Executive', 1, 1, 1, 1, 1, 1, ?, ?)
    `).run(name, email, phone, passwordHash, now, now);
  }

  const insertCat = db.prepare(`
    INSERT OR IGNORE INTO categories (name, is_default, created_at)
    VALUES (?, 1, ?)
  `);
  for (const catName of DEFAULT_CATEGORIES) {
    insertCat.run(catName, now);
  }
}
