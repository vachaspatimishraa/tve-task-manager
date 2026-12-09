import { SafeUser, TaskPriority, TaskStatus, UserRow } from '../types.js';

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const TIME_RE = /^([01]\d|2[0-3]):([0-5]\d)$/;

export const VALID_PRIORITIES: readonly TaskPriority[] = ['low', 'medium', 'high', 'urgent'];
export const VALID_STATUSES: readonly TaskStatus[] = ['pending', 'in_progress', 'completed'];

export function normalizeEmail(raw: string): string {
  return raw.trim().toLowerCase();
}

export function isValidEmail(raw: string): boolean {
  return EMAIL_RE.test(normalizeEmail(raw));
}

/**
 * Normalizes phone numbers consistently to E.164-like format (+91XXXXXXXXXX for 10-digit Indian numbers).
 */
export function normalizePhone(raw: string): string | null {
  const cleaned = raw.replace(/[\s\-().]/g, '');
  if (/^\d{10}$/.test(cleaned)) {
    return `+91${cleaned}`;
  }
  if (/^0\d{10}$/.test(cleaned)) {
    return `+91${cleaned.slice(1)}`;
  }
  if (/^\+[1-9]\d{7,14}$/.test(cleaned)) {
    return cleaned;
  }
  if (/^[1-9]\d{9,14}$/.test(cleaned)) {
    return `+${cleaned}`;
  }
  return null;
}

export function isValidDateString(value: string): boolean {
  if (!DATE_RE.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00`);
  return !Number.isNaN(parsed.getTime());
}

export function isValidTimeString(value: string): boolean {
  return TIME_RE.test(value);
}

/** Combines YYYY-MM-DD and HH:mm into a sortable local-time timestamp string. */
export function combineDueAt(dueDate: string, dueTime: string): string {
  return `${dueDate}T${dueTime}:00`;
}

export function getDeadlineState(dueAt: string, status: TaskStatus): 'completed' | 'overdue' | 'due_today' | 'upcoming' {
  if (status === 'completed') return 'completed';
  const now = new Date();
  const due = new Date(dueAt);
  if (Number.isNaN(due.getTime())) return 'upcoming';
  if (due.getTime() < now.getTime()) return 'overdue';
  const sameDay =
    due.getFullYear() === now.getFullYear() &&
    due.getMonth() === now.getMonth() &&
    due.getDate() === now.getDate();
  return sameDay ? 'due_today' : 'upcoming';
}

export function toSafeUser(row: UserRow): SafeUser {
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    phone: row.phone,
    authProvider: row.auth_provider,
    role: row.role,
    department: row.department,
    canAddTask: row.can_add_task === 1,
    canAssignTask: row.can_assign_task === 1,
    emailVerified: row.email_verified === 1,
    phoneVerified: row.phone_verified === 1,
    isActive: row.is_active === 1,
    mustChangePassword: row.must_change_password === 1,
    promotedBy: row.promoted_by,
    promotedAt: row.promoted_at,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function nowIso(): string {
  return new Date().toISOString();
}
