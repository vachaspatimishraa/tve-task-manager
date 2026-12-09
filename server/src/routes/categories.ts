import { Router } from 'express';
import { DatabaseSync } from 'node:sqlite';
import {
  hasTaskPermission,
  requirePasswordRotated,
  requireSuperAdmin,
} from '../middleware/auth.js';
import { recordAudit } from '../services/auditService.js';
import { nowIso } from '../utils/validators.js';

export interface CategoryRow {
  id: number;
  name: string;
  is_default: number;
  created_by: number | null;
  created_at: string;
}

/** Returns an existing category (case-insensitive) or creates a new one. */
export function resolveOrCreateCategory(
  db: DatabaseSync,
  rawName: string,
  userId: number,
): CategoryRow {
  const cleanName = rawName.trim().replace(/\s+/g, ' ');
  const existing = db
    .prepare('SELECT * FROM categories WHERE name = ? COLLATE NOCASE')
    .get(cleanName) as CategoryRow | undefined;
  if (existing) {
    return existing;
  }

  const now = nowIso();
  const inserted = db
    .prepare('INSERT INTO categories (name, is_default, created_by, created_at) VALUES (?, 0, ?, ?)')
    .run(cleanName, userId, now);
  const created = db
    .prepare('SELECT * FROM categories WHERE id = ?')
    .get(Number(inserted.lastInsertRowid)) as unknown as CategoryRow;

  recordAudit(db, userId, 'category', created.id, 'category_created', { name: created.name });
  return created;
}

export function createCategoriesRouter(
  db: DatabaseSync,
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>,
): Router {
  const router = Router();
  router.use(authenticate, requirePasswordRotated);

  router.get('/', (_req, res) => {
    const categories = db
      .prepare(`
        SELECT c.*, COUNT(t.id) AS task_count
        FROM categories c
        LEFT JOIN tasks t ON t.category_id = c.id AND t.deleted_at IS NULL
        GROUP BY c.id
        ORDER BY c.is_default DESC, c.name ASC
      `)
      .all();
    res.json({ categories });
  });

  router.post('/', (req, res) => {
    if (!hasTaskPermission(req.user!, 'add_task')) {
      res.status(403).json({ error: 'Add Task permission is required to create categories.' });
      return;
    }

    const name = String(req.body?.name ?? '').trim();
    if (name.length < 2 || name.length > 60) {
      res.status(400).json({ error: 'Category name must be between 2 and 60 characters.' });
      return;
    }

    const category = resolveOrCreateCategory(db, name, req.user!.id);
    res.status(201).json({ category });
  });

  router.delete('/:id', requireSuperAdmin, (req, res) => {
    const id = Number(req.params.id);
    const existing = db.prepare('SELECT * FROM categories WHERE id = ?').get(id) as
      | CategoryRow
      | undefined;
    if (!existing) {
      res.status(404).json({ error: 'Category not found.' });
      return;
    }

    db.prepare('DELETE FROM categories WHERE id = ?').run(id);
    recordAudit(db, req.user!.id, 'category', id, 'category_deleted', { name: existing.name });
    res.json({ deleted: true });
  });

  return router;
}
