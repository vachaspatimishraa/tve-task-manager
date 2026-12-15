import { DbClient } from '../db/client.js';
import { nowIso } from '../utils/validators.js';
import { EmailService } from './emailService.js';

let notificationEmailService: EmailService | null = null;

/** Registers an optional EmailService used to send background notification emails. */
export function setNotificationEmailService(service: EmailService | null): void {
  notificationEmailService = service;
}

/** Writes an immutable audit trail entry for Super Admin oversight. */
export async function recordAudit(
  db: DbClient,
  actorId: number | null,
  entityType: 'user' | 'task' | 'category' | 'auth',
  entityId: number | null,
  action: string,
  details: Record<string, unknown> = {},
): Promise<void> {
  await db.execute(
    `
    INSERT INTO audit_logs (actor_id, entity_type, entity_id, action, details_json, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
    `,
    actorId,
    entityType,
    entityId,
    action,
    JSON.stringify(details),
    nowIso(),
  );
}

/** Creates an in-app notification for a target user and dispatches an optional SMTP email. */
export async function createNotification(
  db: DbClient,
  userId: number,
  taskId: number | null,
  title: string,
  message: string,
): Promise<void> {
  await db.execute(
    `
    INSERT INTO notifications (user_id, task_id, title, message, is_read, created_at)
    VALUES (?, ?, ?, ?, 0, ?)
    `,
    userId,
    taskId,
    title,
    message,
    nowIso(),
  );

  if (notificationEmailService?.isConfigured && notificationEmailService.sendNotifications) {
    const recipient = await db.queryOne<{
      name: string;
      email: string;
      is_active: number;
      email_verified: number;
    }>('SELECT name, email, is_active, email_verified FROM users WHERE id = ?', userId);

    if (recipient && recipient.is_active === 1 && recipient.email_verified === 1) {
      void notificationEmailService
        .sendNotificationEmail(recipient.email, recipient.name, title, message)
        .catch((err) => console.error('Failed to send notification email:', err));
    }
  }
}
