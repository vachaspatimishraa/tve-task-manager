import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import rateLimit from 'express-rate-limit';
import helmet from 'helmet';
import { DbClient } from './db/client.js';
import { createAuthMiddleware } from './middleware/auth.js';
import { createAuditAndNotificationsRouter } from './routes/auditAndNotifications.js';
import { createAuthRouter } from './routes/auth.js';
import { createCategoriesRouter } from './routes/categories.js';
import { createTasksRouter } from './routes/tasks.js';
import { createUsersRouter } from './routes/users.js';
import { GoogleTokenVerifier } from './services/googleAuthService.js';
import { EmailService } from './services/emailService.js';
import { OtpService } from './services/otpService.js';

export interface AppOptions {
  db: DbClient;
  jwtSecret: string;
  otpService: OtpService;
  verifyGoogleIdToken: GoogleTokenVerifier;
  uploadDir: string;
  googleClientId?: string;
  emailService?: EmailService;
  corsOrigins?: string[];
  authRateLimitMax?: number;
  apiRateLimitMax?: number;
}

/** Creates the configured Express application without binding a network port. */
export function createApp(options: AppOptions): express.Express {
  const {
    db,
    jwtSecret,
    otpService,
    verifyGoogleIdToken,
    uploadDir,
    emailService,
    corsOrigins = [],
    authRateLimitMax = 30,
    apiRateLimitMax = 300,
  } = options;
  const app = express();

  app.set('trust proxy', 1);
  app.use(
    helmet({
      crossOriginResourcePolicy: { policy: 'cross-origin' },
    }),
  );
  app.use(
    cors({
      origin: (origin, cb) => {
        // Allow native mobile/desktop clients (no Origin header) and configured web origins.
        // In non-production, allow local dev when CORS_ORIGINS is unset.
        if (!origin) {
          cb(null, true);
          return;
        }
        if (corsOrigins.includes(origin)) {
          cb(null, true);
          return;
        }
        if (process.env.NODE_ENV !== 'production' && corsOrigins.length === 0) {
          cb(null, true);
          return;
        }
        cb(new Error('Origin not allowed by CORS policy.'));
      },
      credentials: true,
    }),
  );
  app.use(express.json({ limit: '2mb' }));

  const apiLimiter = rateLimit({
    windowMs: 60 * 1000,
    limit: apiRateLimitMax,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    message: { error: 'Too many requests, please slow down.' },
  });

  const authLimiter = rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: authRateLimitMax,
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    message: { error: 'Too many authentication attempts. Please try again later.' },
  });

  app.use('/api', apiLimiter);
  app.use('/api/auth/login', authLimiter);
  app.use('/api/auth/register', authLimiter);
  app.use('/api/auth/verify-otp', authLimiter);
  app.use('/api/auth/resend-otp', authLimiter);
  app.use('/api/auth/forgot-password', authLimiter);
  app.use('/api/auth/reset-password', authLimiter);

  const authenticate = createAuthMiddleware(db, jwtSecret);

  app.get('/api/health', async (_req, res) => {
    try {
      await db.queryOne('SELECT 1 AS ok');
      res.json({
        status: 'ok',
        company: 'Vinay Enterprises',
        db: db.dialect,
        smtpConfigured: Boolean(emailService?.isConfigured),
        googleConfigured: Boolean(options.googleClientId),
        uptimeSeconds: Math.floor(process.uptime()),
      });
    } catch {
      res.status(503).json({
        status: 'error',
        company: 'Vinay Enterprises',
        db: 'unreachable',
      });
    }
  });

  app.use(
    '/api/auth',
    createAuthRouter({ db, jwtSecret, otpService, verifyGoogleIdToken, authenticate, emailService }),
  );
  app.use('/api/users', createUsersRouter({ db, authenticate }));
  app.use('/api/categories', createCategoriesRouter(db, authenticate));
  app.use('/api/tasks', createTasksRouter({ db, uploadDir, authenticate }));

  const { notificationsRouter, auditRouter } = createAuditAndNotificationsRouter(db, authenticate);
  app.use('/api/notifications', notificationsRouter);
  app.use('/api/audit-logs', auditRouter);

  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof Error && err.message === 'Origin not allowed by CORS policy.') {
      res.status(403).json({ error: err.message });
      return;
    }
    console.error('Unhandled server error:', err);
    res.status(500).json({ error: 'Internal server error.' });
  });

  return app;
}
