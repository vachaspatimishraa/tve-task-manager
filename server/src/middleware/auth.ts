import jwt from 'jsonwebtoken';
import { NextFunction, Request, Response } from 'express';
import { DbClient } from '../db/client.js';
import { SafeUser, UserRow } from '../types.js';
import { toSafeUser } from '../utils/validators.js';

interface AccessPayload {
  userId: number;
  kind: 'access';
}

export function signAccessToken(userId: number, secret: string): string {
  const payload: AccessPayload = { userId, kind: 'access' };
  return jwt.sign(payload, secret, { expiresIn: '7d' });
}

/** Authenticates Bearer JWT and reloads user permissions from the database. */
export function createAuthMiddleware(db: DbClient, jwtSecret: string) {
  return async function authenticate(req: Request, res: Response, next: NextFunction): Promise<void> {
    try {
      const authHeader = req.headers.authorization;
      if (!authHeader || !authHeader.startsWith('Bearer ')) {
        res.status(401).json({ error: 'Authentication required.' });
        return;
      }

      const token = authHeader.slice('Bearer '.length).trim();
      let decoded: AccessPayload;
      try {
        decoded = jwt.verify(token, jwtSecret) as AccessPayload;
      } catch {
        res.status(401).json({ error: 'Invalid or expired session token.' });
        return;
      }

      if (decoded.kind !== 'access' || typeof decoded.userId !== 'number') {
        res.status(401).json({ error: 'Invalid session token type.' });
        return;
      }

      const row = await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', decoded.userId);

      if (!row) {
        res.status(401).json({ error: 'User account not found.' });
        return;
      }

      if (row.is_active !== 1) {
        res.status(403).json({ error: 'Your account has been deactivated by Super Admin.' });
        return;
      }

      if (row.email_verified !== 1) {
        res.status(403).json({ error: 'Email OTP verification is required.' });
        return;
      }

      req.user = toSafeUser(row);
      next();
    } catch (err) {
      next(err);
    }
  };
}

/** Blocks access to workspace routes until a default Super Admin changes their bootstrap password. */
export function requirePasswordRotated(req: Request, res: Response, next: NextFunction): void {
  if (req.user?.mustChangePassword) {
    res.status(403).json({
      error: 'Please change the default Super Admin password before accessing the workspace.',
      code: 'PASSWORD_CHANGE_REQUIRED',
    });
    return;
  }
  next();
}

export function requireSuperAdmin(req: Request, res: Response, next: NextFunction): void {
  if (req.user?.role !== 'super_admin') {
    res.status(403).json({ error: 'Super Admin authority required.' });
    return;
  }
  next();
}

export function requireAdminOrSuper(req: Request, res: Response, next: NextFunction): void {
  if (req.user?.role !== 'super_admin' && req.user?.role !== 'admin') {
    res.status(403).json({ error: 'Admin or Super Admin access required.' });
    return;
  }
  next();
}

export function hasTaskPermission(user: SafeUser, permission: 'add_task' | 'assign_task'): boolean {
  if (user.role === 'super_admin') return true;
  if (user.role !== 'admin') return false;
  return permission === 'add_task' ? user.canAddTask : user.canAssignTask;
}

export function requirePermission(permission: 'add_task' | 'assign_task') {
  return (req: Request, res: Response, next: NextFunction): void => {
    if (!req.user || !hasTaskPermission(req.user, permission)) {
      const label = permission === 'add_task' ? 'Add Task' : 'Assign Task';
      res.status(403).json({ error: `Permission denied: "${label}" permission is not enabled for your account.` });
      return;
    }
    next();
  };
}
