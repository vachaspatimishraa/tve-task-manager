import { Router } from 'express';
import { DbClient } from '../db/client.js';
import { requirePasswordRotated, requireSuperAdmin } from '../middleware/auth.js';

export function createAuditAndNotificationsRouter(
  db: DbClient,
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>,
): { notificationsRouter: Router; auditRouter: Router } {
  const notificationsRouter = Router();
  notificationsRouter.use(authenticate, requirePasswordRotated);

  notificationsRouter.get('/', async (req, res, next) => {
    try {
      const notifications = await db.queryAll<Record<string, unknown>>(
        `
        SELECT id, task_id AS "taskId", title, message, is_read AS "isRead", created_at AS "createdAt"
        FROM notifications
        WHERE user_id = ?
        ORDER BY id DESC LIMIT 50
        `,
        req.user!.id,
      );

      const unread = await db.queryOne<{ cnt: number | string }>(
        'SELECT COUNT(*) AS cnt FROM notifications WHERE user_id = ? AND is_read = 0',
        req.user!.id,
      );

      res.json({
        unreadCount: Number(unread?.cnt ?? 0),
        notifications: notifications.map((n) => ({
          ...n,
          isRead: n.isRead === 1,
        })),
      });
    } catch (err) {
      next(err);
    }
  });

  notificationsRouter.patch('/:id/read', async (req, res, next) => {
    try {
      const id = Number(req.params.id);
      await db.execute(
        'UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?',
        id,
        req.user!.id,
      );
      res.json({ updated: true });
    } catch (err) {
      next(err);
    }
  });

  notificationsRouter.post('/read-all', async (req, res, next) => {
    try {
      await db.execute('UPDATE notifications SET is_read = 1 WHERE user_id = ?', req.user!.id);
      res.json({ updated: true });
    } catch (err) {
      next(err);
    }
  });

  const auditRouter = Router();
  auditRouter.use(authenticate, requirePasswordRotated, requireSuperAdmin);

  auditRouter.get('/', async (req, res, next) => {
    try {
      const page = Math.max(1, Number(req.query.page ?? 1) || 1);
      const limit = Math.min(300, Math.max(1, Number(req.query.limit ?? 100) || 100));
      const offset = (page - 1) * limit;
      const totalRow = await db.queryOne<{ total: number | string }>(
        'SELECT COUNT(*) AS total FROM audit_logs',
      );
      const total = Number(totalRow?.total ?? 0);
      const totalPages = Math.max(1, Math.ceil(total / limit));
      const logs = await db.queryAll<Record<string, unknown>>(
        `
        SELECT al.id, al.actor_id AS "actorId", al.entity_type AS "entityType", al.entity_id AS "entityId",
          al.action, al.details_json AS "detailsJson", al.created_at AS "createdAt",
          u.name AS "actorName", u.email AS "actorEmail", u.role AS "actorRole"
        FROM audit_logs al
        LEFT JOIN users u ON u.id = al.actor_id
        ORDER BY al.id DESC
        LIMIT ? OFFSET ?
        `,
        limit,
        offset,
      );
      res.json({
        logs,
        pagination: { page, limit, total, totalPages, hasMore: page < totalPages },
      });
    } catch (err) {
      next(err);
    }
  });

  return { notificationsRouter, auditRouter };
}
