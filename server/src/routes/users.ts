import { Router } from 'express';
import { DatabaseSync } from 'node:sqlite';
import { queryAll, queryOne } from '../db/connection.js';
import {
  hasTaskPermission,
  requirePasswordRotated,
  requireSuperAdmin,
} from '../middleware/auth.js';
import { createNotification, recordAudit } from '../services/auditService.js';
import { UserRow } from '../types.js';
import { nowIso, toSafeUser } from '../utils/validators.js';

export interface UsersRouterDeps {
  db: DatabaseSync;
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>;
}

/** User directory, assignee lookup, and Super Admin role/permission control endpoints. */
export function createUsersRouter(deps: UsersRouterDeps): Router {
  const { db, authenticate } = deps;
  const router = Router();

  router.use(authenticate, requirePasswordRotated);

  /** Lists active verified employees eligible to receive task assignments (supports ?q= search & ?limit=). */
  router.get('/assignees', (req, res) => {
    if (!hasTaskPermission(req.user!, 'assign_task')) {
      res.status(403).json({ error: 'Assign Task permission is required to view assignees.' });
      return;
    }

    const q = String(req.query.q ?? '').trim().toLowerCase();
    const limit = Math.min(100, Math.max(1, Number(req.query.limit ?? 50) || 50));
    const conditions = ['is_active = 1', 'email_verified = 1'];
    const params: Array<string | number> = [];

    if (q) {
      const like = `%${q}%`;
      conditions.push('(LOWER(name) LIKE ? OR LOWER(email) LIKE ? OR LOWER(COALESCE(phone, \'\')) LIKE ? OR LOWER(department) LIKE ?)');
      params.push(like, like, like, like);
    }

    const rows = db
      .prepare(`
        SELECT id, name, email, phone, role, department
        FROM users
        WHERE ${conditions.join(' AND ')}
        ORDER BY
          CASE role WHEN 'user' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END,
          name ASC
        LIMIT ?
      `)
      .all(...params, limit) as Array<{
      id: number;
      name: string;
      email: string;
      phone: string | null;
      role: string;
      department: string;
    }>;

    res.json({ assignees: rows });
  });

  /** Super Admin directory showing paginated users' details and task workload statistics. */
  router.get('/', requireSuperAdmin, (req, res) => {
    const q = String(req.query.q ?? '').trim().toLowerCase();
    const roleFilter = String(req.query.role ?? '').trim().toLowerCase();
    const page = Math.max(1, Number(req.query.page ?? 1) || 1);
    const limit = Math.min(100, Math.max(1, Number(req.query.limit ?? 50) || 50));
    const offset = (page - 1) * limit;

    const conditions: string[] = [];
    const params: Array<string | number> = [];
    if (roleFilter === 'super_admin' || roleFilter === 'admin' || roleFilter === 'user') {
      conditions.push('u.role = ?');
      params.push(roleFilter);
    }
    if (q) {
      const like = `%${q}%`;
      conditions.push('(LOWER(u.name) LIKE ? OR LOWER(u.email) LIKE ? OR LOWER(COALESCE(u.phone, \'\')) LIKE ? OR LOWER(u.department) LIKE ?)');
      params.push(like, like, like, like);
    }

    const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    const countRow = queryOne<{ total: number }>(
      db,
      `SELECT COUNT(*) AS total FROM users u ${whereClause}`,
      ...params,
    );
    const total = countRow?.total ?? 0;
    const totalPages = Math.max(1, Math.ceil(total / limit));

    const users = queryAll<
      UserRow & {
        assigned_total: number;
        pending_count: number;
        in_progress_count: number;
        completed_count: number;
        overdue_count: number;
        created_count: number;
      }
    >(
      db,
      `
        SELECT u.*,
          (SELECT COUNT(*) FROM tasks t WHERE t.assigned_to = u.id AND t.deleted_at IS NULL) AS assigned_total,
          (SELECT COUNT(*) FROM tasks t WHERE t.assigned_to = u.id AND t.status = 'pending' AND t.deleted_at IS NULL) AS pending_count,
          (SELECT COUNT(*) FROM tasks t WHERE t.assigned_to = u.id AND t.status = 'in_progress' AND t.deleted_at IS NULL) AS in_progress_count,
          (SELECT COUNT(*) FROM tasks t WHERE t.assigned_to = u.id AND t.status = 'completed' AND t.deleted_at IS NULL) AS completed_count,
          (SELECT COUNT(*) FROM tasks t WHERE t.assigned_to = u.id AND t.status != 'completed' AND t.deleted_at IS NULL AND t.due_at < ?) AS overdue_count,
          (SELECT COUNT(*) FROM tasks t WHERE t.created_by = u.id AND t.deleted_at IS NULL) AS created_count
        FROM users u
        ${whereClause}
        ORDER BY
          CASE u.role WHEN 'super_admin' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END,
          u.created_at DESC
        LIMIT ? OFFSET ?
      `,
      nowIso(),
      ...params,
      limit,
      offset,
    );

    res.json({
      users: users.map((u) => ({
        ...toSafeUser(u),
        stats: {
          assignedTotal: u.assigned_total,
          pendingCount: u.pending_count,
          inProgressCount: u.in_progress_count,
          completedCount: u.completed_count,
          overdueCount: u.overdue_count,
          createdCount: u.created_count,
        },
      })),
      pagination: {
        page,
        limit,
        total,
        totalPages,
        hasMore: page < totalPages,
      },
    });
  });

  /** Returns a user's profile, task history, and recent audit activity. */
  router.get('/:id/overview', requireSuperAdmin, (req, res) => {
    const targetId = Number(req.params.id);
    const user = db.prepare('SELECT * FROM users WHERE id = ?').get(targetId) as UserRow | undefined;
    if (!user) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }

    const assignedTasks = db
      .prepare(`
        SELECT t.*, c.name AS creator_name
        FROM tasks t
        LEFT JOIN users c ON c.id = t.created_by
        WHERE t.assigned_to = ?
        ORDER BY t.deleted_at IS NOT NULL ASC, t.due_at ASC
      `)
      .all(targetId);

    const createdTasks = db
      .prepare(`
        SELECT t.*, a.name AS assignee_name
        FROM tasks t
        LEFT JOIN users a ON a.id = t.assigned_to
        WHERE t.created_by = ?
        ORDER BY t.created_at DESC
      `)
      .all(targetId);

    const recentActivity = db
      .prepare(`
        SELECT * FROM audit_logs
        WHERE actor_id = ? OR (entity_type = 'user' AND entity_id = ?)
        ORDER BY id DESC LIMIT 40
      `)
      .all(targetId, targetId);

    res.json({
      user: toSafeUser(user),
      assignedTasks,
      createdTasks,
      recentActivity,
    });
  });

  /** Super Admin endpoint to promote/demote Users <-> Admins and toggle Add Task / Assign Task permissions. */
  router.patch('/:id/role-permissions', requireSuperAdmin, (req, res) => {
    const targetId = Number(req.params.id);
    const target = db.prepare('SELECT * FROM users WHERE id = ?').get(targetId) as UserRow | undefined;
    if (!target) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }

    if (target.role === 'super_admin') {
      res.status(400).json({ error: 'Super Admin authority cannot be altered via this endpoint.' });
      return;
    }

    const nextRole = req.body?.role !== undefined ? String(req.body.role) : target.role;
    if (nextRole !== 'admin' && nextRole !== 'user') {
      res.status(400).json({ error: 'Role must be either "admin" or "user".' });
      return;
    }

    const nextIsActive =
      req.body?.isActive !== undefined ? (req.body.isActive ? 1 : 0) : target.is_active;
    const nextDepartment =
      req.body?.department !== undefined
        ? String(req.body.department).trim() || target.department
        : target.department;

    // Only Admins hold Add Task / Assign Task permissions; demoting to User clears them cleanly.
    const nextCanAddTask =
      nextRole === 'admin'
        ? req.body?.canAddTask !== undefined
          ? req.body.canAddTask
            ? 1
            : 0
          : target.can_add_task
        : 0;
    const nextCanAssignTask =
      nextRole === 'admin'
        ? req.body?.canAssignTask !== undefined
          ? req.body.canAssignTask
            ? 1
            : 0
          : target.can_assign_task
        : 0;

    const now = nowIso();
    const promotedBy = nextRole === 'admin' ? req.user!.id : null;
    const promotedAt = nextRole === 'admin' ? (target.promoted_at ?? now) : null;

    db.prepare(`
      UPDATE users
      SET role = ?, department = ?, can_add_task = ?, can_assign_task = ?,
          is_active = ?, promoted_by = ?, promoted_at = ?, updated_at = ?
      WHERE id = ?
    `).run(
      nextRole,
      nextDepartment,
      nextCanAddTask,
      nextCanAssignTask,
      nextIsActive,
      promotedBy,
      promotedAt,
      now,
      targetId,
    );

    const updated = queryOne<UserRow>(db, 'SELECT * FROM users WHERE id = ?', targetId)!;
    recordAudit(db, req.user!.id, 'user', targetId, 'role_permissions_updated', {
      role: nextRole,
      canAddTask: nextCanAddTask === 1,
      canAssignTask: nextCanAssignTask === 1,
      isActive: nextIsActive === 1,
    });

    const permSummary =
      nextRole === 'admin'
        ? `Admin (Add Task: ${nextCanAddTask ? 'ON' : 'OFF'}, Assign Task: ${nextCanAssignTask ? 'ON' : 'OFF'})`
        : 'User';
    createNotification(
      db,
      targetId,
      null,
      'Role & Permissions Updated',
      `Super Admin updated your access to: ${permSummary}.`,
    );

    res.json({ user: toSafeUser(updated) });
  });

  return router;
}
