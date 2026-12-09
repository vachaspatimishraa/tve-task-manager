import { Router } from 'express';
import { DatabaseSync } from 'node:sqlite';
import { requirePasswordRotated, requireSuperAdmin } from '../middleware/auth.js';

export function createAuditAndNotificationsRouter(
  db: DatabaseSync,
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>,
): { notificationsRouter: Router; auditRouter: Router } {
  const notificationsRouter = Router();
  notificationsRouter.use(authenticate, requirePasswordRotated);

  notificationsRouter.get('/', (req, res) => {
    const notifications = db
      .prepare(`
        SELECT id, task_id AS taskId, title, message, is_read AS isRead, created_at AS createdAt
        FROM notifications
        WHERE user_id = ?
        ORDER BY id DESC LIMIT 50
      `)
      .all(req.user!.id);

    const unread = db
      .prepare('SELECT COUNT(*) AS cnt FROM notifications WHERE user_id = ? AND is_read = 0')
      .get(req.user!.id) as { cnt: number };

    res.json({
      unreadCount: unread.cnt,
      notifications: notifications.map((n: Record<string, unknown>) => ({
        ...n,
        isRead: n.isRead === 1,
      })),
    });
  });

  notificationsRouter.patch('/:id/read', (req, res) => {
    const id = Number(req.params.id);
    db.prepare('UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?').run(
      id,
      req.user!.id,
    );
    res.json({ updated: true });
  });

  notificationsRouter.post('/read-all', (req, res) => {
    db.prepare('UPDATE notifications SET is_read = 1 WHERE user_id = ?').run(req.user!.id);
    res.json({ updated: true });
  });

  const auditRouter = Router();
  auditRouter.use(authenticate, requirePasswordRotated, requireSuperAdmin);

  auditRouter.get('/', (req, res) => {
    const page = Math.max(1, Number(req.query.page ?? 1) || 1);
    const limit = Math.min(300, Math.max(1, Number(req.query.limit ?? 100) || 100));
    const offset = (page - 1) * limit;
    const totalRow = db.prepare('SELECT COUNT(*) AS total FROM audit_logs').get() as { total: number };
    const total = totalRow.total;
    const totalPages = Math.max(1, Math.ceil(total / limit));
    const logs = db
      .prepare(`
        SELECT al.id, al.actor_id AS actorId, al.entity_type AS entityType, al.entity_id AS entityId,
          al.action, al.details_json AS detailsJson, al.created_at AS createdAt,
          u.name AS actorName, u.email AS actorEmail, u.role AS actorRole
        FROM audit_logs al
        LEFT JOIN users u ON u.id = al.actor_id
        ORDER BY al.id DESC
        LIMIT ? OFFSET ?
      `)
      .all(limit, offset);
    res.json({
      logs,
      pagination: { page, limit, total, totalPages, hasMore: page < totalPages },
    });
  });

  return { notificationsRouter, auditRouter };
}
