import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { DbClient } from '../db/client.js';
import {
  requirePasswordRotated,
  requireSuperAdmin,
  signAccessToken,
} from '../middleware/auth.js';
import { recordAudit } from '../services/auditService.js';
import { EmailService } from '../services/emailService.js';
import { GoogleTokenVerifier } from '../services/googleAuthService.js';
import { OtpError, OtpService } from '../services/otpService.js';
import { OtpChannel, UserRow } from '../types.js';
import {
  isValidEmail,
  normalizeEmail,
  normalizePhone,
  nowIso,
  toSafeUser,
} from '../utils/validators.js';

export interface AuthRouterDeps {
  db: DbClient;
  jwtSecret: string;
  otpService: OtpService;
  verifyGoogleIdToken: GoogleTokenVerifier;
  authenticate: ReturnType<typeof import('../middleware/auth.js').createAuthMiddleware>;
  emailService?: EmailService;
}

async function findUserByIdentifier(db: DbClient, identifier: string): Promise<UserRow | undefined> {
  const trimmed = identifier.trim();
  if (trimmed.includes('@')) {
    return db.queryOne<UserRow>('SELECT * FROM users WHERE LOWER(email) = LOWER(?)', normalizeEmail(trimmed));
  }
  const phone = normalizePhone(trimmed);
  if (!phone) return undefined;
  return db.queryOne<UserRow>('SELECT * FROM users WHERE phone = ?', phone);
}

/** Authentication routes (login, email OTP signup, Google Sign-In, password reset, SMTP check). */
export function createAuthRouter(deps: AuthRouterDeps): Router {
  const { db, jwtSecret, otpService, verifyGoogleIdToken, authenticate, emailService } = deps;
  const router = Router();

  router.post('/register', async (req, res) => {
    try {
      const name = String(req.body?.name ?? '').trim();
      const rawEmail = String(req.body?.email ?? '');
      const rawPhone = String(req.body?.phone ?? '');
      const password = String(req.body?.password ?? '');
      const department = String(req.body?.department ?? 'General').trim() || 'General';

      if (name.length < 2) {
        res.status(400).json({ error: 'Name must be at least 2 characters.' });
        return;
      }
      if (!isValidEmail(rawEmail)) {
        res.status(400).json({ error: 'Please provide a valid email address.' });
        return;
      }
      const phone = normalizePhone(rawPhone);
      if (!phone) {
        res.status(400).json({ error: 'Please provide a valid 10-digit or E.164 phone number.' });
        return;
      }
      if (password.length < 6) {
        res.status(400).json({ error: 'Password must be at least 6 characters.' });
        return;
      }

      const email = normalizeEmail(rawEmail);
      const existingByEmail = await db.queryOne<UserRow>(
        'SELECT * FROM users WHERE LOWER(email) = LOWER(?)',
        email,
      );
      const existingByPhone = await db.queryOne<UserRow>(
        'SELECT * FROM users WHERE phone = ?',
        phone,
      );

      if (existingByEmail && existingByPhone && existingByEmail.id !== existingByPhone.id) {
        res.status(409).json({ error: 'Email and phone belong to different existing accounts.' });
        return;
      }

      const existing = existingByEmail ?? existingByPhone;
      const passwordHash = bcrypt.hashSync(password, 10);
      const now = nowIso();
      let userId: number;

      if (existing) {
        const fullyVerified = existing.email_verified === 1;
        const matchesEmail = existing.email.toLowerCase() === email;
        if (fullyVerified || !matchesEmail) {
          res.status(409).json({ error: 'An account with this email or phone number already exists.' });
          return;
        }
        // Refresh incomplete self-registration details before re-sending Email OTP.
        await db.execute(
          `
          UPDATE users
          SET name = ?, phone = ?, department = ?, password_hash = ?, updated_at = ?
          WHERE id = ?
          `,
          name,
          phone,
          department,
          passwordHash,
          now,
          existing.id,
        );
        userId = existing.id;
      } else {
        const insertResult = await db.execute(
          `
            INSERT INTO users (
              name, email, phone, password_hash, auth_provider, role, department,
              can_add_task, can_assign_task, email_verified, phone_verified,
              is_active, must_change_password, created_at, updated_at
            ) VALUES (?, ?, ?, ?, 'local', 'user', ?, 0, 0, 0, 0, 1, 0, ?, ?)
          `,
          name,
          email,
          phone,
          passwordHash,
          department,
          now,
          now,
        );
        userId = Number(insertResult.lastInsertRowid);
        await recordAudit(db, userId, 'user', userId, 'user_registered', { email, phone, department });
      }

      const emailOtp = await otpService.issueOtp(userId, 'signup', 'email', email, false);

      const userRow = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId))!;
      res.status(201).json({
        userId,
        email,
        phone,
        emailVerified: userRow.email_verified === 1,
        sandboxOtp: emailOtp.devPreviewCode,
        sandboxOtps: emailOtp.devPreviewCode ? { email: emailOtp.devPreviewCode } : undefined,
      });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      throw error;
    }
  });

  router.post('/verify-otp', async (req, res, next) => {
    try {
      const userId = Number(req.body?.userId);
      const emailCode = req.body?.emailCode
        ? String(req.body.emailCode)
        : req.body?.code
          ? String(req.body.code)
          : undefined;

      if (!Number.isInteger(userId) || userId <= 0) {
        res.status(400).json({ error: 'Valid userId is required.' });
        return;
      }
      if (!emailCode) {
        res.status(400).json({ error: 'Email OTP code is required.' });
        return;
      }

      const user = await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId);
      if (!user) {
        res.status(404).json({ error: 'Registration account not found.' });
        return;
      }

      const now = nowIso();
      if (user.email_verified !== 1) {
        await otpService.verifyOtp(userId, 'signup', 'email', emailCode);
        await db.execute('UPDATE users SET email_verified = 1, updated_at = ? WHERE id = ?', now, userId);
      }

      const updated = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId))!;
      await recordAudit(db, userId, 'user', userId, 'user_otp_verified', {
        email: updated.email,
      });
      res.json({
        verified: true,
        emailVerified: true,
        token: signAccessToken(userId, jwtSecret),
        user: toSafeUser(updated),
      });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      next(error);
    }
  });

  router.post('/resend-otp', async (req, res, next) => {
    try {
      const userId = Number(req.body?.userId);
      if (!Number.isInteger(userId) || userId <= 0) {
        res.status(400).json({ error: 'Valid userId is required.' });
        return;
      }

      const user = await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId);
      if (!user) {
        res.status(404).json({ error: 'Account not found.' });
        return;
      }

      const issued = await otpService.issueOtp(userId, 'signup', 'email', user.email, true);
      res.json({
        channel: 'email',
        target: user.email,
        expiresAt: issued.expiresAt,
        sandboxOtp: issued.devPreviewCode,
      });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      throw error;
    }
  });

  router.post('/login', async (req, res) => {
    try {
      const identifier = String(req.body?.identifier ?? '');
      const password = String(req.body?.password ?? '');
      if (!identifier.trim() || !password) {
        res.status(400).json({ error: 'Email/phone and password are required.' });
        return;
      }

      const user = await findUserByIdentifier(db, identifier);
      if (!user) {
        res.status(401).json({ error: 'Invalid credentials.' });
        return;
      }

      if (!user.password_hash) {
        res.status(401).json({
          error: 'This account uses Google Sign-In. Please sign in with Google or use Forgot Password to set a password.',
        });
        return;
      }

      if (!bcrypt.compareSync(password, user.password_hash)) {
        res.status(401).json({ error: 'Invalid credentials.' });
        return;
      }

      if (user.is_active !== 1) {
        res.status(403).json({ error: 'Your account has been deactivated by Super Admin.' });
        return;
      }

      if (user.email_verified !== 1) {
        const issued = await otpService.issueOtp(user.id, 'signup', 'email', user.email, false);
        res.status(403).json({
          error: 'Please complete Email OTP verification before signing in.',
          code: 'OTP_VERIFICATION_REQUIRED',
          userId: user.id,
          email: user.email,
          emailVerified: false,
          sandboxOtp: issued.devPreviewCode,
          sandboxOtps: issued.devPreviewCode ? { email: issued.devPreviewCode } : undefined,
        });
        return;
      }

      await recordAudit(db, user.id, 'auth', user.id, 'login_password', { role: user.role });
      res.json({
        token: signAccessToken(user.id, jwtSecret),
        user: toSafeUser(user),
      });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      throw error;
    }
  });

  router.post('/google', async (req, res) => {
    try {
      const idToken = String(req.body?.idToken ?? '').trim();
      if (!idToken) {
        res.status(400).json({ error: 'Google ID token is required.' });
        return;
      }

      const identity = await verifyGoogleIdToken(idToken);
      if (!identity.emailVerified) {
        res.status(403).json({ error: 'Google account email must be verified.' });
        return;
      }

      const now = nowIso();
      let user = await db.queryOne<UserRow>(
        'SELECT * FROM users WHERE google_sub = ? OR LOWER(email) = LOWER(?)',
        identity.sub,
        identity.email,
      );

      if (!user) {
        const inserted = await db.execute(
          `
            INSERT INTO users (
              name, email, phone, password_hash, google_sub, auth_provider, role, department,
              can_add_task, can_assign_task, email_verified, phone_verified,
              is_active, must_change_password, created_at, updated_at
            ) VALUES (?, ?, NULL, NULL, ?, 'google', 'user', 'General', 0, 0, 1, 0, 1, 0, ?, ?)
          `,
          identity.name,
          identity.email,
          identity.sub,
          now,
          now,
        );
        user = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', inserted.lastInsertRowid))!;
        await recordAudit(db, user.id, 'user', user.id, 'user_google_registered', { email: user.email });
      } else {
        if (user.is_active !== 1) {
          res.status(403).json({ error: 'Your account has been deactivated by Super Admin.' });
          return;
        }
        const nextProvider = user.password_hash ? 'both' : 'google';
        await db.execute(
          `
          UPDATE users
          SET google_sub = COALESCE(google_sub, ?),
              auth_provider = ?,
              email_verified = 1,
              updated_at = ?
          WHERE id = ?
          `,
          identity.sub,
          nextProvider,
          now,
          user.id,
        );
        user = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', user.id))!;
      }

      await recordAudit(db, user.id, 'auth', user.id, 'login_google', { role: user.role });
      res.json({
        token: signAccessToken(user.id, jwtSecret),
        user: toSafeUser(user),
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : 'Google authentication failed.';
      res.status(401).json({ error: message });
    }
  });

  router.post('/forgot-password/request', async (req, res) => {
    try {
      const identifier = String(req.body?.identifier ?? '').trim();
      if (!identifier) {
        res.status(400).json({ error: 'Email or phone number is required.' });
        return;
      }

      const user = await findUserByIdentifier(db, identifier);
      if (!user) {
        res.status(404).json({ error: 'No account found matching that email or phone number.' });
        return;
      }
      if (user.is_active !== 1) {
        res.status(403).json({ error: 'Account is deactivated. Contact Super Admin.' });
        return;
      }

      const channel: OtpChannel = 'email';
      const target = user.email;
      const issued = await otpService.issueOtp(user.id, 'password_reset', channel, target, true);
      res.json({
        userId: user.id,
        channel,
        target,
        expiresAt: issued.expiresAt,
        sandboxOtp: issued.devPreviewCode,
      });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      throw error;
    }
  });

  router.post('/forgot-password/reset', async (req, res, next) => {
    try {
      const userId = Number(req.body?.userId);
      const code = String(req.body?.code ?? '');
      const newPassword = String(req.body?.newPassword ?? '');

      if (!Number.isInteger(userId)) {
        res.status(400).json({ error: 'Valid userId is required.' });
        return;
      }
      if (newPassword.length < 6) {
        res.status(400).json({ error: 'New password must be at least 6 characters.' });
        return;
      }

      const user = await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId);
      if (!user) {
        res.status(404).json({ error: 'Account not found.' });
        return;
      }

      await otpService.verifyOtp(userId, 'password_reset', 'email', code);

      const passwordHash = bcrypt.hashSync(newPassword, 10);
      const nextProvider = user.auth_provider === 'google' ? 'both' : user.auth_provider;
      await db.execute(
        `
        UPDATE users
        SET password_hash = ?, auth_provider = ?, must_change_password = 0, updated_at = ?
        WHERE id = ?
        `,
        passwordHash,
        nextProvider,
        nowIso(),
        userId,
      );

      await recordAudit(db, userId, 'auth', userId, 'password_reset_via_otp', { channel: 'email' });
      res.json({ message: 'Password updated successfully. You can now sign in.' });
    } catch (error) {
      if (error instanceof OtpError) {
        res.status(error.statusCode).json({ error: error.message });
        return;
      }
      next(error);
    }
  });

  router.post('/change-password', authenticate, async (req, res, next) => {
    try {
      const userId = req.user!.id;
      const currentPassword = String(req.body?.currentPassword ?? '');
      const newPassword = String(req.body?.newPassword ?? '');

      if (newPassword.length < 6) {
        res.status(400).json({ error: 'New password must be at least 6 characters.' });
        return;
      }

      const row = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId))!;
      if (row.password_hash) {
        if (!currentPassword || !bcrypt.compareSync(currentPassword, row.password_hash)) {
          res.status(400).json({ error: 'Current password is incorrect.' });
          return;
        }
        if (row.must_change_password === 1 && currentPassword === newPassword) {
          res.status(400).json({ error: 'New password must differ from the default bootstrap password.' });
          return;
        }
      }

      const passwordHash = bcrypt.hashSync(newPassword, 10);
      const nextProvider = row.auth_provider === 'google' ? 'both' : row.auth_provider;
      await db.execute(
        `
        UPDATE users
        SET password_hash = ?, auth_provider = ?, must_change_password = 0, updated_at = ?
        WHERE id = ?
        `,
        passwordHash,
        nextProvider,
        nowIso(),
        userId,
      );

      const updated = (await db.queryOne<UserRow>('SELECT * FROM users WHERE id = ?', userId))!;
      await recordAudit(db, userId, 'auth', userId, 'password_changed', {});
      res.json({ user: toSafeUser(updated) });
    } catch (err) {
      next(err);
    }
  });

  router.get('/me', authenticate, (req, res) => {
    res.json({ user: req.user });
  });

  /** Super Admin endpoint for infrastructure teams to verify SMTP credentials and send a test email. */
  router.post(
    '/test-smtp',
    authenticate,
    requirePasswordRotated,
    requireSuperAdmin,
    async (req, res) => {
      if (!emailService?.isConfigured) {
        res.status(400).json({
          ok: false,
          error: 'SMTP settings (SMTP_HOST, SMTP_USER, SMTP_PASS) are not configured on server.',
        });
        return;
      }

      const target = normalizeEmail(String(req.body?.to ?? req.user!.email));
      if (!isValidEmail(target)) {
        res.status(400).json({ ok: false, error: 'Provide a valid recipient email address.' });
        return;
      }

      const verified = await emailService.verifyConnection();
      if (!verified) {
        res.status(502).json({
          ok: false,
          error: 'SMTP connection/authentication failed. Check SMTP_HOST, SMTP_PORT, SMTP_USER, and SMTP_PASS.',
        });
        return;
      }

      await emailService.sendNotificationEmail(
        target,
        req.user!.name,
        'SMTP Configuration Verified',
        'Your Vinay Enterprises Task Manager SMTP relay is connected and working properly.',
      );

      await recordAudit(db, req.user!.id, 'auth', req.user!.id, 'smtp_verified', { to: target });
      res.json({ ok: true, to: target, message: `Test email sent to ${target}.` });
    },
  );

  return router;
}
