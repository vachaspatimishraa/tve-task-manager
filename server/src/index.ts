import { createApp } from './app.js';
import { assertProductionConfig, config } from './config.js';
import { openDatabase } from './db/connection.js';
import { initializeSchema } from './db/schema.js';
import { seedDefaults } from './db/seed.js';
import { createGoogleTokenVerifier } from './services/googleAuthService.js';
import { EmailService } from './services/emailService.js';
import { OtpService } from './services/otpService.js';
import { setNotificationEmailService } from './services/auditService.js';

assertProductionConfig();

const db = openDatabase(config.dbPath);
initializeSchema(db);
seedDefaults(db);

const emailService = new EmailService({
  smtp: config.smtp,
  sendNotifications: config.smtp.sendNotifications,
});
setNotificationEmailService(emailService);

const otpService = new OtpService(db, {
  otpMode: config.otpMode,
  emailDeliveryMode: config.emailDeliveryMode,
  nodeEnv: config.nodeEnv,
  ttlMinutes: config.otpTtlMinutes,
  resendCooldownSeconds: config.otpResendCooldownSeconds,
  emailService,
});

const app = createApp({
  db,
  jwtSecret: config.jwtSecret,
  otpService,
  verifyGoogleIdToken: createGoogleTokenVerifier(config.googleClientId),
  uploadDir: config.uploadDir,
  googleClientId: config.googleClientId,
  emailService,
  corsOrigins: config.corsOrigins,
});

const server = app.listen(config.port, '0.0.0.0', () => {
  console.log(`Vinay Enterprises Task Manager API listening on http://0.0.0.0:${config.port}`);
  if (emailService.isConfigured && config.emailDeliveryMode !== 'sandbox') {
    void emailService.verifyConnection().then((ok) => {
      console.log(ok ? 'SMTP connected and ready for Email OTP & notifications.' : 'SMTP connection failed — check credentials.');
    });
  } else {
    console.log('Email OTP running in sandbox mode (configure SMTP_* in .env for live email delivery).');
  }
});

let shuttingDown = false;
function gracefulShutdown(signal: string): void {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`Received ${signal}; shutting down gracefully...`);
  server.close(() => {
    try {
      db.exec('PRAGMA wal_checkpoint(TRUNCATE);');
      db.close();
    } catch (err) {
      console.error('Error closing database:', err);
    }
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}

process.on('SIGINT', () => gracefulShutdown('SIGINT'));
process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
