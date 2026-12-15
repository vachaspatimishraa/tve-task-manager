import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import multer from 'multer';
import { Router } from 'express';
import { DbClient } from '../db/client.js';
import {
  hasTaskPermission,
  requireAdminOrSuper,
  requirePasswordRotated,
  requirePermission,
  requireSuperAdmin,
} from '../middleware/auth.js';
import { createNotification, recordAudit } from '../services/auditService.js';
import {
  AttachmentRow,
  AttachmentType,
  SafeUser,
  TaskPriority,
  TaskRow,
  TaskStatus,
  UserRow,
} from '../types.js';
import { resolveSafeUploadPath, validateUploadedFileMagicBytes } from '../utils/fileSecurity.js';
import {
  combineDueAt,
  getDeadlineState,
  isValidDateString,
  isValidTimeString,
  nowIso,
  VALID_PRIORITIES,
  VALID_STATUSES,
} from '../utils/validators.js';
import { resolveOrCreateCategory } from './categories.js';

const ALLOWED_EXTENSIONS = new Set([
  '.pdf',
  '.doc',
  '.docx',
  '.xls',
  '.xlsx',
  '.csv',
  '.txt',
  '.png',
  '.jpg',
  '.jpeg',
  '.webp',
]);

interface EnrichedTaskRow extends TaskRow {
  creator_name: string | null;
  assignee_name: string | null;
  assignee_email: string | null;
  assigner_name: string | null;
  completer_name: string | null;
  deleter_name: string | null;
  attachment_count: number | string;
  comment_count: number | string;
}

function canAccessTask(user: SafeUser, task: TaskRow): boolean {
  if (user.role === 'super_admin') return true;
  if (task.deleted_at !== null) return false;
  if (user.role === 'admin') return true;
  return task.assigned_to === user.id;
}

function cleanupUploadedFiles(files: Express.Multer.File[] | undefined): void {
  if (!files) return;
  for (const file of files) {
    fs.rmSync(file.path, { force: true });
  }
}

function escapeCsvCell(value: unknown): string {
  const str = String(value ?? '');
  const safe = /^[=+\-@\t\r]/.test(str) ? `'${str}` : str;
  return `"${safe.replace(/"/g, '""')}"`;
}

function formatTaskDto(row: EnrichedTaskRow) {
  return {
    id: row.id,
    title: row.title,
    description: row.description,
    priority: row.priority,
    categoryId: row.category_id,
    categoryName: row.category_name,
    dueDate: row.due_date,
    dueTime: row.due_time,
    dueAt: row.due_at,
    deadlineState: getDeadlineState(row.due_at, row.status),
    status: row.status,
    createdBy: row.created_by,
    creatorName: row.creator_name,
    assignedTo: row.assigned_to,
    assigneeName: row.assignee_name,
    assigneeEmail: row.assignee_email,
    assignedBy: row.assigned_by,
    assignerName: row.assigner_name,
    assignedAt: row.assigned_at,
    completedBy: row.completed_by,
    completerName: row.completer_name,
    completedAt: row.completed_at,
    completionNote: row.completion_note,
    deletedAt: row.deleted_at,
    deletedBy: row.deleted_by,
    deleterName: row.deleter_name,
    attachmentCount: Number(row.attachment_count ?? 0),
    commentCount: Number(row.comment_count ?? 0),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

const TASK_SELECT_SQL = `
  SELECT t.*,
    cu.name AS creator_name,
    au.name AS assignee_name,
    au.email AS assignee_email,
    asu.name AS assigner_name,
    cou.name AS completer_name,
    du.name AS deleter_name,
    (SELECT COUNT(*) FROM task_attachments ta WHERE ta.task_id = t.id) AS attachment_count,
    (SELECT COUNT(*) FROM task_comments tc WHERE tc.task_id = t.id) AS comment_count
  FROM tasks t
  LEFT JOIN users cu ON cu.id = t.created_by
  LEFT JOIN users au ON au.id = t.assigned_to
  LEFT JOIN users asu ON asu.id = t.assigned_by
  LEFT JOIN users cou ON cou.id = t.completed_by
  LEFT JOIN users du ON du.id = t.deleted_by
`;

async function saveAttachmentRows(
  db: DbClient,
  taskId: number,
  userId: number,
  type: AttachmentType,
  files: Express.Multer.File[] | undefined,
): Promise<void> {
  if (!files || files.length === 0) return;
  const now = nowIso();
  const sql = `
    INSERT INTO task_attachments (
      task_id, uploaded_by, attachment_type, original_name, stored_name, mime_type, size_bytes, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `;
  for (const file of files) {
    await db.execute(
      sql,
      taskId,
      userId,
      type,
      file.originalname,
      file.filename,
      file.mimetype || 'application/octet-stream',
      file.size,
      now,
    );
  }
}

export interface TasksRouterDeps {
  db: DbClient;
  uploadDir: string;
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>;
}

/** Task CRUD, hybrid category binding, attachments, completion, soft-delete Trash, stats, and CSV export. */
export function createTasksRouter(deps: TasksRouterDeps): Router {
  const { db, uploadDir, authenticate } = deps;
  fs.mkdirSync(uploadDir, { recursive: true });

  const upload = multer({
    storage: multer.diskStorage({
      destination: (_req, _file, cb) => cb(null, uploadDir),
      filename: (_req, file, cb) => {
        const ext = path.extname(file.originalname).toLowerCase();
        cb(null, `${crypto.randomUUID()}${ext}`);
      },
    }),
    limits: { fileSize: 10 * 1024 * 1024, files: 10 },
    fileFilter: (_req, file, cb) => {
      const ext = path.extname(file.originalname).toLowerCase();
      if (!ALLOWED_EXTENSIONS.has(ext)) {
        cb(new Error(`Unsupported attachment file type: ${ext || 'unknown'}`));
        return;
      }
      cb(null, true);
    },
  });

  const router = Router();
  router.use(authenticate, requirePasswordRotated);

  function uploadFilesMiddleware(fieldName: string, maxCount: number) {
    return (req: import('express').Request, res: import('express').Response, next: import('express').NextFunction) => {
      upload.array(fieldName, maxCount)(req, res, (err) => {
        if (err) {
          res.status(400).json({ error: err.message });
          return;
        }
        const files = req.files as Express.Multer.File[] | undefined;
        if (files && files.length > 0) {
          for (const file of files) {
            if (!validateUploadedFileMagicBytes(file.path, file.originalname)) {
              cleanupUploadedFiles(files);
              res.status(400).json({
                error: `File "${file.originalname}" failed content verification (magic bytes do not match extension).`,
              });
              return;
            }
          }
        }
        next();
      });
    };
  }

  async function buildFilteredQuery(
    req: import('express').Request,
    pagination?: { limit: number; offset: number },
  ) {
    const user = req.user!;
    const conditions: string[] = [];
    const params: Array<string | number> = [];

    const includeDeleted = req.query.includeDeleted === 'true' && user.role === 'super_admin';
    const onlyDeleted = req.query.onlyDeleted === 'true' && user.role === 'super_admin';

    if (onlyDeleted) {
      conditions.push('t.deleted_at IS NOT NULL');
    } else if (!includeDeleted) {
      conditions.push('t.deleted_at IS NULL');
    }

    if (user.role === 'user') {
      conditions.push('t.assigned_to = ?');
      params.push(user.id);
    }

    const search = String(req.query.search ?? '').trim();
    if (search) {
      conditions.push('(LOWER(t.title) LIKE LOWER(?) OR LOWER(t.description) LIKE LOWER(?) OR LOWER(t.category_name) LIKE LOWER(?))');
      const like = `%${search}%`;
      params.push(like, like, like);
    }

    const priority = String(req.query.priority ?? '').trim();
    if (priority && VALID_PRIORITIES.includes(priority as TaskPriority)) {
      conditions.push('t.priority = ?');
      params.push(priority);
    }

    const status = String(req.query.status ?? '').trim();
    if (status && VALID_STATUSES.includes(status as TaskStatus)) {
      conditions.push('t.status = ?');
      params.push(status);
    }

    const category = String(req.query.category ?? '').trim();
    if (category) {
      conditions.push('LOWER(t.category_name) = LOWER(?)');
      params.push(category);
    }

    const assignedTo = req.query.assignedTo ? Number(req.query.assignedTo) : null;
    if (assignedTo && Number.isInteger(assignedTo) && user.role !== 'user') {
      conditions.push('t.assigned_to = ?');
      params.push(assignedTo);
    }

    if (req.query.unassignedOnly === 'true' && user.role !== 'user') {
      conditions.push('t.assigned_to IS NULL');
    }

    if (req.query.overdueOnly === 'true') {
      conditions.push("t.status != 'completed' AND t.due_at < ?");
      params.push(nowIso());
    }

    if (req.query.dueTodayOnly === 'true') {
      conditions.push("t.status != 'completed' AND t.due_date = ?");
      params.push(nowIso().slice(0, 10));
    }

    const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    const sortBy = String(req.query.sortBy ?? 'due_at');
    const orderClause =
      sortBy === 'priority'
        ? `ORDER BY CASE t.priority WHEN 'urgent' THEN 0 WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END, t.due_at ASC`
        : sortBy === 'created_at'
          ? 'ORDER BY t.created_at DESC'
          : 'ORDER BY t.due_at ASC, t.id DESC';

    const countRow = await db.queryOne<{ total: number | string }>(
      `SELECT COUNT(*) AS total FROM tasks t ${whereClause}`,
      ...params,
    );
    const total = Number(countRow?.total ?? 0);

    const limitClause = pagination ? 'LIMIT ? OFFSET ?' : '';
    const queryParams = pagination ? [...params, pagination.limit, pagination.offset] : params;

    const rows = await db.queryAll<EnrichedTaskRow>(
      `${TASK_SELECT_SQL} ${whereClause} ${orderClause} ${limitClause}`,
      ...queryParams,
    );

    return { tasks: rows.map(formatTaskDto), total };
  }

  router.get('/stats', async (req, res, next) => {
    try {
      const user = req.user!;
      const now = nowIso();
      const todayPrefix = now.slice(0, 10);
      const scopeSql = user.role === 'user' ? 'AND assigned_to = ?' : '';
      const scopeParams = user.role === 'user' ? [user.id] : [];

      const summary = (await db.queryOne<Record<string, number | string | null>>(
        `
        SELECT
          COUNT(*) AS total,
          SUM(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) AS pending,
          SUM(CASE WHEN status = 'in_progress' THEN 1 ELSE 0 END) AS in_progress,
          SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed,
          SUM(CASE WHEN status != 'completed' AND due_at < ? THEN 1 ELSE 0 END) AS overdue,
          SUM(CASE WHEN status != 'completed' AND due_date = ? THEN 1 ELSE 0 END) AS due_today,
          SUM(CASE WHEN assigned_to IS NULL THEN 1 ELSE 0 END) AS unassigned
        FROM tasks
        WHERE deleted_at IS NULL ${scopeSql}
        `,
        now,
        todayPrefix,
        ...scopeParams,
      )) ?? {};

      const trashedRow =
        user.role === 'super_admin'
          ? ((await db.queryOne<{ cnt: number | string }>(
              'SELECT COUNT(*) AS cnt FROM tasks WHERE deleted_at IS NOT NULL',
            )) ?? { cnt: 0 })
          : { cnt: 0 };

      const byCategoryRaw = await db.queryAll<{
        categoryName: string;
        total: number | string;
        completed: number | string | null;
      }>(
        `
        SELECT category_name AS "categoryName",
          COUNT(*) AS total,
          SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS completed
        FROM tasks
        WHERE deleted_at IS NULL ${scopeSql}
        GROUP BY category_name
        ORDER BY total DESC
        `,
        ...scopeParams,
      );

      const byAssigneeRaw =
        user.role !== 'user'
          ? await db.queryAll<{
              userId: number;
              name: string;
              department: string;
              total: number | string;
              completed: number | string | null;
              overdue: number | string | null;
            }>(
              `
              SELECT u.id AS "userId", u.name, u.department,
                COUNT(t.id) AS total,
                SUM(CASE WHEN t.status = 'completed' THEN 1 ELSE 0 END) AS completed,
                SUM(CASE WHEN t.status != 'completed' AND t.due_at < ? THEN 1 ELSE 0 END) AS overdue
              FROM users u
              INNER JOIN tasks t ON t.assigned_to = u.id AND t.deleted_at IS NULL
              GROUP BY u.id
              ORDER BY total DESC
              `,
              now,
            )
          : [];

      res.json({
        stats: {
          total: Number(summary.total ?? 0),
          pending: Number(summary.pending ?? 0),
          inProgress: Number(summary.in_progress ?? 0),
          completed: Number(summary.completed ?? 0),
          overdue: Number(summary.overdue ?? 0),
          dueToday: Number(summary.due_today ?? 0),
          unassigned: Number(summary.unassigned ?? 0),
          trashed: Number(trashedRow.cnt ?? 0),
        },
        byCategory: byCategoryRaw.map((c) => ({
          categoryName: c.categoryName,
          total: Number(c.total ?? 0),
          completed: Number(c.completed ?? 0),
        })),
        byAssignee: byAssigneeRaw.map((a) => ({
          userId: a.userId,
          name: a.name,
          department: a.department,
          total: Number(a.total ?? 0),
          completed: Number(a.completed ?? 0),
          overdue: Number(a.overdue ?? 0),
        })),
      });
    } catch (err) {
      next(err);
    }
  });

  router.get('/export/csv', requireAdminOrSuper, async (req, res, next) => {
    try {
      const { tasks } = await buildFilteredQuery(req, { limit: 5000, offset: 0 });
    const headers = [
      'ID',
      'Title',
      'Description',
      'Priority',
      'Category',
      'Status',
      'Deadline State',
      'Due Date',
      'Due Time',
      'Created By',
      'Assigned To',
      'Completed At',
      'Created At',
    ];
    const lines = [
      headers.map(escapeCsvCell).join(','),
      ...tasks.map((t) =>
        [
          t.id,
          t.title,
          t.description,
          t.priority,
          t.categoryName,
          t.status,
          t.deadlineState,
          t.dueDate,
          t.dueTime,
          t.creatorName ?? '',
          t.assigneeName ?? 'Unassigned',
          t.completedAt ?? '',
          t.createdAt,
        ]
          .map(escapeCsvCell)
          .join(','),
      ),
    ];

    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', 'attachment; filename="vinay-enterprises-tasks.csv"');
    res.send(lines.join('\n'));
    } catch (err) {
      next(err);
    }
  });

  router.get('/', async (req, res, next) => {
    try {
      const page = Math.max(1, Number(req.query.page ?? 1) || 1);
      const limit = Math.min(200, Math.max(1, Number(req.query.limit ?? 50) || 50));
      const offset = (page - 1) * limit;
      const { tasks, total } = await buildFilteredQuery(req, { limit, offset });
      const totalPages = Math.max(1, Math.ceil(total / limit));
      res.json({
        tasks,
        pagination: {
          page,
          limit,
          total,
          totalPages,
          hasMore: page < totalPages,
        },
      });
    } catch (err) {
      next(err);
    }
  });

  router.get('/:id', async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const row = await db.queryOne<EnrichedTaskRow>(`${TASK_SELECT_SQL} WHERE t.id = ?`, taskId);
      if (!row || !canAccessTask(req.user!, row)) {
        res.status(404).json({ error: 'Task not found.' });
        return;
      }

      const attachments = await db.queryAll<AttachmentRow & { uploader_name: string | null }>(
        `
        SELECT ta.*, u.name AS uploader_name
        FROM task_attachments ta
        LEFT JOIN users u ON u.id = ta.uploaded_by
        WHERE ta.task_id = ?
        ORDER BY ta.id ASC
        `,
        taskId,
      );

      const comments = await db.queryAll<Record<string, unknown>>(
        `
        SELECT tc.id, tc.task_id AS "taskId", tc.user_id AS "userId", tc.body, tc.created_at AS "createdAt",
          u.name AS "authorName", u.role AS "authorRole"
        FROM task_comments tc
        LEFT JOIN users u ON u.id = tc.user_id
        WHERE tc.task_id = ?
        ORDER BY tc.id ASC
        `,
        taskId,
      );

      const activity = await db.queryAll<Record<string, unknown>>(
        `
        SELECT al.id, al.action, al.details_json AS "detailsJson", al.created_at AS "createdAt",
          u.name AS "actorName", u.role AS "actorRole"
        FROM audit_logs al
        LEFT JOIN users u ON u.id = al.actor_id
        WHERE al.entity_type = 'task' AND al.entity_id = ?
        ORDER BY al.id DESC
        `,
        taskId,
      );

      res.json({
        task: formatTaskDto(row),
        attachments: attachments.map((a) => ({
          id: a.id,
          taskId: a.task_id,
          uploadedBy: a.uploaded_by,
          uploaderName: a.uploader_name,
          attachmentType: a.attachment_type,
          originalName: a.original_name,
          mimeType: a.mime_type,
          sizeBytes: a.size_bytes,
          createdAt: a.created_at,
        })),
        comments,
        activity,
      });
    } catch (err) {
      next(err);
    }
  });

  const getEnrichedTask = async (id: number) =>
    (await db.queryOne<EnrichedTaskRow>(`${TASK_SELECT_SQL} WHERE t.id = ?`, id))!;

  router.post(
    '/',
    requirePermission('add_task'),
    uploadFilesMiddleware('attachments', 10),
    async (req, res, next) => {
      const files = req.files as Express.Multer.File[] | undefined;
      try {
        const title = String(req.body?.title ?? '').trim();
        const description = String(req.body?.description ?? '').trim();
        const priority = String(req.body?.priority ?? 'medium').trim().toLowerCase() as TaskPriority;
        const categoryName = String(req.body?.categoryName ?? '').trim();
        const dueDate = String(req.body?.dueDate ?? '').trim();
        const dueTime = String(req.body?.dueTime ?? '').trim();
        const rawAssignedTo = req.body?.assignedTo;

        if (title.length < 2) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Task title must be at least 2 characters.' });
          return;
        }
        if (!VALID_PRIORITIES.includes(priority)) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Priority must be low, medium, high, or urgent.' });
          return;
        }
        if (categoryName.length < 2 || categoryName.length > 60) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Category must be between 2 and 60 characters.' });
          return;
        }
        if (!isValidDateString(dueDate)) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Due date must be in YYYY-MM-DD format.' });
          return;
        }
        if (!isValidTimeString(dueTime)) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Due time must be in HH:mm (24-hour) format.' });
          return;
        }

        let assignedTo: number | null = null;
        if (rawAssignedTo !== undefined && rawAssignedTo !== null && String(rawAssignedTo).trim() !== '') {
          if (!hasTaskPermission(req.user!, 'assign_task')) {
            cleanupUploadedFiles(files);
            res.status(403).json({
              error: 'Permission denied: "Assign Task" permission is required to assign tasks.',
            });
            return;
          }
          const candidateId = Number(rawAssignedTo);
          const assignee = await db.queryOne<{ id: number; name: string }>(
            'SELECT id, name FROM users WHERE id = ? AND is_active = 1 AND email_verified = 1',
            candidateId,
          );
          if (!assignee) {
            cleanupUploadedFiles(files);
            res.status(400).json({ error: 'Selected assignee is invalid or not verified.' });
            return;
          }
          assignedTo = assignee.id;
        }

        const category = await resolveOrCreateCategory(db, categoryName, req.user!.id);
        const now = nowIso();
        const dueAt = combineDueAt(dueDate, dueTime);

        const inserted = await db.execute(
          `
            INSERT INTO tasks (
              title, description, priority, category_id, category_name,
              due_date, due_time, due_at, status,
              created_by, assigned_to, assigned_by, assigned_at,
              created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?, ?, ?, ?, ?)
          `,
          title,
          description,
          priority,
          category.id,
          category.name,
          dueDate,
          dueTime,
          dueAt,
          req.user!.id,
          assignedTo,
          assignedTo ? req.user!.id : null,
          assignedTo ? now : null,
          now,
          now,
        );

        const taskId = Number(inserted.lastInsertRowid);
        await saveAttachmentRows(db, taskId, req.user!.id, 'task_doc', files);

        await recordAudit(db, req.user!.id, 'task', taskId, 'task_created', {
          title,
          priority,
          categoryName: category.name,
          assignedTo,
          attachmentCount: files?.length ?? 0,
        });

        if (assignedTo && assignedTo !== req.user!.id) {
          await createNotification(
            db,
            assignedTo,
            taskId,
            'New Task Assigned',
            `${req.user!.name} assigned "${title}" (${priority.toUpperCase()}) due ${dueDate} ${dueTime}.`,
          );
        }

        res.status(201).json({ task: formatTaskDto(await getEnrichedTask(taskId)) });
      } catch (error) {
        cleanupUploadedFiles(files);
        next(error);
      }
    },
  );

  router.patch('/:id', requireAdminOrSuper, async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const existing = await db.queryOne<TaskRow>(
        'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
        taskId,
      );
      if (!existing) {
        res.status(404).json({ error: 'Active task not found.' });
        return;
      }

      const nextTitle =
        req.body?.title !== undefined ? String(req.body.title).trim() : existing.title;
      const nextDescription =
        req.body?.description !== undefined ? String(req.body.description).trim() : existing.description;
      const nextPriority =
        req.body?.priority !== undefined
          ? (String(req.body.priority).trim().toLowerCase() as TaskPriority)
          : existing.priority;
      const nextDueDate =
        req.body?.dueDate !== undefined ? String(req.body.dueDate).trim() : existing.due_date;
      const nextDueTime =
        req.body?.dueTime !== undefined ? String(req.body.dueTime).trim() : existing.due_time;

      if (nextTitle.length < 2) {
        res.status(400).json({ error: 'Task title must be at least 2 characters.' });
        return;
      }
      if (!VALID_PRIORITIES.includes(nextPriority)) {
        res.status(400).json({ error: 'Invalid priority.' });
        return;
      }
      if (!isValidDateString(nextDueDate) || !isValidTimeString(nextDueTime)) {
        res.status(400).json({ error: 'Invalid due date or time.' });
        return;
      }

      let categoryId = existing.category_id;
      let categoryName = existing.category_name;
      if (req.body?.categoryName !== undefined) {
        const resolved = await resolveOrCreateCategory(db, String(req.body.categoryName), req.user!.id);
        categoryId = resolved.id;
        categoryName = resolved.name;
      }

      const now = nowIso();
      await db.execute(
        `
        UPDATE tasks
        SET title = ?, description = ?, priority = ?, category_id = ?, category_name = ?,
            due_date = ?, due_time = ?, due_at = ?, updated_at = ?
        WHERE id = ?
        `,
        nextTitle,
        nextDescription,
        nextPriority,
        categoryId,
        categoryName,
        nextDueDate,
        nextDueTime,
        combineDueAt(nextDueDate, nextDueTime),
        now,
        taskId,
      );

      await recordAudit(db, req.user!.id, 'task', taskId, 'task_updated', { title: nextTitle });
      res.json({ task: formatTaskDto(await getEnrichedTask(taskId)) });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/:id/attachments',
    requireAdminOrSuper,
    uploadFilesMiddleware('attachments', 10),
    async (req, res, next) => {
      const files = req.files as Express.Multer.File[] | undefined;
      try {
        const taskId = Number(req.params.id);
        const existing = await db.queryOne<TaskRow>(
          'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
          taskId,
        );
        if (!existing) {
          cleanupUploadedFiles(files);
          res.status(404).json({ error: 'Active task not found.' });
          return;
        }
        if (!files || files.length === 0) {
          res.status(400).json({ error: 'At least one attachment file is required.' });
          return;
        }

        await saveAttachmentRows(db, taskId, req.user!.id, 'task_doc', files);
        await recordAudit(db, req.user!.id, 'task', taskId, 'attachments_added', { count: files.length });
        res.status(201).json({ added: files.length });
      } catch (err) {
        cleanupUploadedFiles(files);
        next(err);
      }
    },
  );

  router.delete('/:id/attachments/:attachmentId', requireAdminOrSuper, async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const attachmentId = Number(req.params.attachmentId);

      const existing = await db.queryOne<TaskRow>(
        'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
        taskId,
      );
      if (!existing) {
        res.status(404).json({ error: 'Active task not found.' });
        return;
      }

      const attachment = await db.queryOne<AttachmentRow>(
        'SELECT * FROM task_attachments WHERE id = ? AND task_id = ?',
        attachmentId,
        taskId,
      );
      if (!attachment) {
        res.status(404).json({ error: 'Attachment not found.' });
        return;
      }

      fs.rmSync(resolveSafeUploadPath(uploadDir, attachment.stored_name), { force: true });
      await db.execute(
        'DELETE FROM task_attachments WHERE id = ? AND task_id = ?',
        attachmentId,
        taskId,
      );
      await recordAudit(db, req.user!.id, 'task', taskId, 'attachment_deleted', {
        attachmentId,
        originalName: attachment.original_name,
      });
      res.json({ deleted: true, attachmentId });
    } catch (err) {
      next(err);
    }
  });

  router.patch('/:id/assign', requirePermission('assign_task'), async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const existing = await db.queryOne<TaskRow>(
        'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
        taskId,
      );
      if (!existing) {
        res.status(404).json({ error: 'Active task not found.' });
        return;
      }

      const rawAssignee = req.body?.assignedTo;
      let nextAssignedTo: number | null = null;
      if (rawAssignee !== null && rawAssignee !== undefined && String(rawAssignee).trim() !== '') {
        const candidateId = Number(rawAssignee);
        const assignee = await db.queryOne<{ id: number; name: string }>(
          'SELECT id, name FROM users WHERE id = ? AND is_active = 1 AND email_verified = 1',
          candidateId,
        );
        if (!assignee) {
          res.status(400).json({ error: 'Selected assignee is invalid or not verified.' });
          return;
        }
        nextAssignedTo = assignee.id;
      }

      const now = nowIso();
      await db.execute(
        `
        UPDATE tasks
        SET assigned_to = ?, assigned_by = ?, assigned_at = ?, updated_at = ?
        WHERE id = ?
        `,
        nextAssignedTo,
        nextAssignedTo ? req.user!.id : null,
        nextAssignedTo ? now : null,
        now,
        taskId,
      );

      await recordAudit(db, req.user!.id, 'task', taskId, 'task_assigned', {
        previousAssignee: existing.assigned_to,
        newAssignee: nextAssignedTo,
      });

      if (nextAssignedTo && nextAssignedTo !== req.user!.id) {
        await createNotification(
          db,
          nextAssignedTo,
          taskId,
          'Task Assigned to You',
          `${req.user!.name} assigned "${existing.title}" due ${existing.due_date} ${existing.due_time}.`,
        );
      }

      res.json({ task: formatTaskDto(await getEnrichedTask(taskId)) });
    } catch (err) {
      next(err);
    }
  });

  router.patch(
    '/:id/status',
    (req, res, next) => {
      if (req.is('multipart/form-data')) {
        uploadFilesMiddleware('proofs', 5)(req, res, next);
        return;
      }
      next();
    },
    async (req, res, next) => {
      const files = req.files as Express.Multer.File[] | undefined;
      try {
        const taskId = Number(req.params.id);
        const existing = await db.queryOne<TaskRow>(
          'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
          taskId,
        );
        if (!existing) {
          cleanupUploadedFiles(files);
          res.status(404).json({ error: 'Active task not found.' });
          return;
        }

        const user = req.user!;
        if (user.role === 'user' && existing.assigned_to !== user.id) {
          cleanupUploadedFiles(files);
          res.status(403).json({ error: 'You can only update tasks assigned to you.' });
          return;
        }

        const nextStatus = String(req.body?.status ?? '') as TaskStatus;
        if (!VALID_STATUSES.includes(nextStatus)) {
          cleanupUploadedFiles(files);
          res.status(400).json({ error: 'Status must be pending, in_progress, or completed.' });
          return;
        }

        if (user.role === 'user' && existing.status === 'completed' && nextStatus !== 'completed') {
          cleanupUploadedFiles(files);
          res.status(403).json({ error: 'Only an Admin or Super Admin can reopen a completed task.' });
          return;
        }

        const completionNote =
          req.body?.completionNote !== undefined
            ? String(req.body.completionNote).trim()
            : existing.completion_note;
        const now = nowIso();
        const isCompleting = nextStatus === 'completed';

        await db.execute(
          `
          UPDATE tasks
          SET status = ?,
              completed_by = ?,
              completed_at = ?,
              completion_note = ?,
              updated_at = ?
          WHERE id = ?
          `,
          nextStatus,
          isCompleting ? user.id : null,
          isCompleting ? now : null,
          isCompleting ? completionNote : null,
          now,
          taskId,
        );

        await saveAttachmentRows(db, taskId, user.id, 'completion_proof', files);
        await recordAudit(db, user.id, 'task', taskId, `task_status_${nextStatus}`, {
          completionNote: isCompleting ? completionNote : null,
        });

        if (isCompleting) {
          const notifyIds = new Set<number>();
          if (existing.created_by !== user.id) notifyIds.add(existing.created_by);
          const superAdmins = await db.queryAll<{ id: number }>(
            "SELECT id FROM users WHERE role = 'super_admin' AND is_active = 1",
          );
          for (const sa of superAdmins) {
            if (sa.id !== user.id) notifyIds.add(sa.id);
          }
          for (const recipientId of notifyIds) {
            await createNotification(
              db,
              recipientId,
              taskId,
              'Task Completed',
              `${user.name} marked "${existing.title}" as completed.`,
            );
          }
        }

        res.json({ task: formatTaskDto(await getEnrichedTask(taskId)) });
      } catch (error) {
        cleanupUploadedFiles(files);
        next(error);
      }
    },
  );

  router.delete('/:id', requireAdminOrSuper, async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const permanent = req.query.permanent === 'true';
      const existing = await db.queryOne<TaskRow>('SELECT * FROM tasks WHERE id = ?', taskId);
      if (!existing) {
        res.status(404).json({ error: 'Task not found.' });
        return;
      }

      if (permanent) {
        if (req.user!.role !== 'super_admin') {
          res.status(403).json({ error: 'Only Super Admin can permanently purge tasks from Trash.' });
          return;
        }
        const attachments = await db.queryAll<{ stored_name: string }>(
          'SELECT stored_name FROM task_attachments WHERE task_id = ?',
          taskId,
        );
        for (const att of attachments) {
          fs.rmSync(resolveSafeUploadPath(uploadDir, att.stored_name), { force: true });
        }
        await db.execute('DELETE FROM tasks WHERE id = ?', taskId);
        await recordAudit(db, req.user!.id, 'task', taskId, 'task_purged', { title: existing.title });
        res.json({ deleted: true, permanent: true });
        return;
      }

      if (existing.deleted_at !== null) {
        res.status(400).json({ error: 'Task is already in Trash.' });
        return;
      }

      const now = nowIso();
      await db.execute(
        'UPDATE tasks SET deleted_at = ?, deleted_by = ?, updated_at = ? WHERE id = ?',
        now,
        req.user!.id,
        now,
        taskId,
      );

      await recordAudit(db, req.user!.id, 'task', taskId, 'task_deleted', { title: existing.title });

      if (req.user!.role !== 'super_admin') {
        const superAdmins = await db.queryAll<{ id: number }>(
          "SELECT id FROM users WHERE role = 'super_admin' AND is_active = 1",
        );
        for (const sa of superAdmins) {
          await createNotification(
            db,
            sa.id,
            taskId,
            'Task Moved to Trash',
            `${req.user!.name} deleted "${existing.title}". You can inspect or restore it from Trash.`,
          );
        }
      }

      res.json({ deleted: true, permanent: false });
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/restore', requireSuperAdmin, async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const existing = await db.queryOne<TaskRow>('SELECT * FROM tasks WHERE id = ?', taskId);
      if (!existing || existing.deleted_at === null) {
        res.status(404).json({ error: 'Deleted task not found in Trash.' });
        return;
      }

      await db.execute(
        'UPDATE tasks SET deleted_at = NULL, deleted_by = NULL, updated_at = ? WHERE id = ?',
        nowIso(),
        taskId,
      );
      await recordAudit(db, req.user!.id, 'task', taskId, 'task_restored', { title: existing.title });

      res.json({ task: formatTaskDto(await getEnrichedTask(taskId)) });
    } catch (err) {
      next(err);
    }
  });

  router.get('/:id/attachments/:attachmentId/download', async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const attachmentId = Number(req.params.attachmentId);

      const task = await db.queryOne<TaskRow>('SELECT * FROM tasks WHERE id = ?', taskId);
      if (!task || !canAccessTask(req.user!, task)) {
        res.status(403).json({ error: 'Access denied for this task attachment.' });
        return;
      }

      const attachment = await db.queryOne<AttachmentRow>(
        'SELECT * FROM task_attachments WHERE id = ? AND task_id = ?',
        attachmentId,
        taskId,
      );
      if (!attachment) {
        res.status(404).json({ error: 'Attachment not found.' });
        return;
      }

      const diskPath = resolveSafeUploadPath(uploadDir, attachment.stored_name);
      if (!fs.existsSync(diskPath)) {
        res.status(404).json({ error: 'Attachment file missing on server.' });
        return;
      }

      res.download(diskPath, attachment.original_name);
    } catch (err) {
      next(err);
    }
  });

  router.post('/:id/comments', async (req, res, next) => {
    try {
      const taskId = Number(req.params.id);
      const body = String(req.body?.body ?? '').trim();
      if (!body) {
        res.status(400).json({ error: 'Comment text is required.' });
        return;
      }

      const task = await db.queryOne<TaskRow>(
        'SELECT * FROM tasks WHERE id = ? AND deleted_at IS NULL',
        taskId,
      );
      if (!task || !canAccessTask(req.user!, task)) {
        res.status(404).json({ error: 'Active task not found.' });
        return;
      }

      const now = nowIso();
      const inserted = await db.execute(
        'INSERT INTO task_comments (task_id, user_id, body, created_at) VALUES (?, ?, ?, ?)',
        taskId,
        req.user!.id,
        body,
        now,
      );

      const targets = new Set<number>();
      if (task.created_by !== req.user!.id) targets.add(task.created_by);
      if (task.assigned_to && task.assigned_to !== req.user!.id) targets.add(task.assigned_to);
      for (const targetId of targets) {
        await createNotification(
          db,
          targetId,
          taskId,
          'New Task Comment',
          `${req.user!.name} commented on "${task.title}": ${body.slice(0, 80)}`,
        );
      }

      res.status(201).json({
        comment: {
          id: Number(inserted.lastInsertRowid),
          taskId,
          userId: req.user!.id,
          authorName: req.user!.name,
          authorRole: req.user!.role,
          body,
          createdAt: now,
        },
      });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
