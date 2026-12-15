import dotenv from 'dotenv';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

dotenv.config();

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const serverRoot = path.resolve(__dirname, '..');

const DEV_JWT_FALLBACK = 'vinay-enterprises-local-dev-jwt-secret-2026';

/** Runtime configuration resolved from environment variables with safe local defaults. */
export const config = {
  port: Number(process.env.PORT ?? 4000),
  nodeEnv: process.env.NODE_ENV ?? 'development',
  jwtSecret: process.env.JWT_SECRET ?? DEV_JWT_FALLBACK,
  corsOrigins: (process.env.CORS_ORIGINS ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean),
  dbPath: process.env.DB_PATH ?? path.join(serverRoot, 'data', 'vinay_tasks.db'),
  databaseUrl: process.env.DATABASE_URL ?? '',
  databaseSsl: (process.env.DATABASE_SSL ?? 'auto') as 'auto' | 'true' | 'false' | 'no-verify',
  uploadDir: process.env.UPLOAD_DIR ?? path.join(serverRoot, 'uploads'),
  otpMode: (process.env.OTP_MODE ?? 'live') as 'sandbox' | 'live',
  emailDeliveryMode: (process.env.EMAIL_DELIVERY_MODE ?? 'smtp') as 'auto' | 'smtp' | 'sandbox',
  otpTtlMinutes: Number(process.env.OTP_TTL_MINUTES ?? 5),
  otpResendCooldownSeconds: Number(process.env.OTP_RESEND_COOLDOWN_SECONDS ?? 60),
  superAdmin: {
    name: process.env.SUPER_ADMIN_NAME ?? 'Vinay Super Admin',
    email: (process.env.SUPER_ADMIN_EMAIL ?? 'superadmin@vinayenterprises.com').trim().toLowerCase(),
    phone: process.env.SUPER_ADMIN_PHONE ?? '+919999999999',
    password: process.env.SUPER_ADMIN_PASSWORD ?? 'VinayAdmin@123',
  },
  googleClientId: process.env.GOOGLE_CLIENT_ID ?? '',
  googleClientSecret: process.env.GOOGLE_CLIENT_SECRET ?? '',
  smtp: {
    host: process.env.SMTP_HOST ?? '',
    port: Number(process.env.SMTP_PORT ?? 587),
    secure: (process.env.SMTP_SECURE ?? 'auto') as 'auto' | 'true' | 'false',
    tlsRejectUnauthorized: process.env.SMTP_TLS_REJECT_UNAUTHORIZED !== 'false',
    user: process.env.SMTP_USER ?? '',
    pass: process.env.SMTP_PASS ?? '',
    from: process.env.SMTP_FROM ?? 'Vinay Enterprises <no-reply@vinayenterprises.com>',
    sendNotifications: process.env.SMTP_SEND_NOTIFICATIONS !== 'false',
  },
};

/** Fails fast in production if insecure development defaults are still active. */
export function assertProductionConfig(): void {
  if (config.nodeEnv !== 'production') return;
  if (!config.jwtSecret || config.jwtSecret === DEV_JWT_FALLBACK || config.jwtSecret.length < 32) {
    throw new Error('SECURITY: JWT_SECRET must be set to a strong (>=32 char) secret in production.');
  }
  if (!config.smtp.host || !config.smtp.user || !config.smtp.pass) {
    throw new Error('SECURITY: SMTP_HOST, SMTP_USER, and SMTP_PASS must be configured in production.');
  }
  if (config.corsOrigins.length === 0) {
    throw new Error('SECURITY: CORS_ORIGINS must be explicitly configured in production.');
  }
  if (config.otpMode === 'sandbox' || config.emailDeliveryMode === 'sandbox') {
    throw new Error('SECURITY: OTP_MODE and EMAIL_DELIVERY_MODE cannot be sandbox in production.');
  }
}
