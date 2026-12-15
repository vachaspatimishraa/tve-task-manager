import { Router } from 'express';
import { DbClient } from '../db/client.js';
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
export async function resolveOrCreateCategory(
  db: DbClient,
  rawName: string,
  userId: number,
): Promise<CategoryRow> {
  const cleanName = rawName.trim().replace(/\s+/g, ' ');
  const existing = await db.queryOne<CategoryRow>(
    'SELECT * FROM categories WHERE LOWER(name) = LOWER(?)',
    cleanName,
  );
  if (existing) {
    return existing;
  }

  const now = nowIso();
  const inserted = await db.execute(
    'INSERT INTO categories (name, is_default, created_by, created_at) VALUES (?, 0, ?, ?)',
    cleanName,
    userId,
    now,
  );
  const created = await db.queryOne<CategoryRow>(
    'SELECT * FROM categories WHERE id = ?',
    inserted.lastInsertRowid,
  );
  if (!created) {
    throw new Error('Failed to load newly created category.');
  }

  await recordAudit(db, userId, 'category', created.id, 'category_created', { name: created.name });
  return created;
}

export function createCategoriesRouter(
  db: DbClient,
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>,
): Router {
  const router = Router();
  router.use(authenticate, requirePasswordRotated);

  router.get('/', async (_req, res, next) => {
    try {
      const categories = await db.queryAll<CategoryRow & { task_count: number | string }>(
        `
        SELECT c.*, COUNT(t.id) AS task_count
        FROM categories c
        LEFT JOIN tasks t ON t.category_id = c.id AND t.deleted_at IS NULL
        GROUP BY c.id
        ORDER BY c.is_default DESC, c.name ASC
        `,
      );
      res.json({
        categories: categories.map((c) => ({
          ...c,
          task_count: Number(c.task_count ?? 0),
        })),
      });
    } catch (err) {
      next(err);
    }
  });

  router.post('/', async (req, res, next) => {
    try {
      if (!hasTaskPermission(req.user!, 'add_task')) {
        res.status(403).json({ error: 'Add Task permission is required to create categories.' });
        return;
      }

      const name = String(req.body?.name ?? '').trim();
      if (name.length < 2 || name.length > 60) {
        res.status(400).json({ error: 'Category name must be between 2 and 60 characters.' });
        return;
      }

      const category = await resolveOrCreateCategory(db, name, req.user!.id);
      res.status(201).json({ category });
    } catch (err) {
      next(err);
    }
  });

  router.delete('/:id', requireSuperAdmin, async (req, res, next) => {
    try {
      const id = Number(req.params.id);
      const existing = await db.queryOne<CategoryRow>('SELECT * FROM categories WHERE id = ?', id);
      if (!existing) {
        res.status(404).json({ error: 'Category not found.' });
        return;
      }

      await db.execute('DELETE FROM categories WHERE id = ?', id);
      await recordAudit(db, req.user!.id, 'category', id, 'category_deleted', { name: existing.name });
      res.json({ deleted: true });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
