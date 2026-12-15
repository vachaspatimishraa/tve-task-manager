import crypto from 'node:crypto';
import { DbClient } from '../db/client.js';
import { OtpChannel, OtpPurpose } from '../types.js';
import { nowIso } from '../utils/validators.js';
import { EmailService } from './emailService.js';

export interface OtpServiceOptions {
  otpMode: 'sandbox' | 'live';
  emailDeliveryMode?: 'auto' | 'smtp' | 'sandbox';
  nodeEnv: string;
  ttlMinutes: number;
  resendCooldownSeconds: number;
  emailService?: EmailService;
}

interface OtpRecord {
  id: number;
  otp_salt: string;
  otp_hash: string;
  expires_at: string;
  attempts: number;
  verified_at: string | null;
  created_at: string;
}

export interface IssuedOtpResult {
  channel: OtpChannel;
  target: string;
  expiresAt: string;
  devPreviewCode?: string;
}

const MAX_ATTEMPTS = 5;

function hashCode(code: string, salt: string): string {
  return crypto.createHash('sha256').update(`${salt}:${code}`).digest('hex');
}

/** Email OTP generation, hashing, delivery, and verification. */
export class OtpService {
  constructor(
    private readonly db: DbClient,
    private readonly options: OtpServiceOptions,
  ) {}

  async issueOtp(
    userId: number,
    purpose: OtpPurpose,
    channel: OtpChannel,
    target: string,
    enforceCooldown = false,
  ): Promise<IssuedOtpResult> {
    if (enforceCooldown && this.options.resendCooldownSeconds > 0) {
      const latest = await this.db.queryOne<{ created_at: string }>(
        `
          SELECT created_at FROM otp_verifications
          WHERE user_id = ? AND purpose = ? AND channel = ?
          ORDER BY id DESC LIMIT 1
        `,
        userId,
        purpose,
        channel,
      );

      if (latest) {
        const elapsedSeconds = (Date.now() - new Date(latest.created_at).getTime()) / 1000;
        if (elapsedSeconds < this.options.resendCooldownSeconds) {
          const waitSeconds = Math.ceil(this.options.resendCooldownSeconds - elapsedSeconds);
          throw new OtpError(`Please wait ${waitSeconds}s before requesting another ${channel} OTP.`, 429);
        }
      }
    }

    // Invalidate any older unverified OTPs for the same user, purpose, and channel.
    const now = nowIso();
    await this.db.execute(
      `
        UPDATE otp_verifications
        SET expires_at = ?
        WHERE user_id = ? AND purpose = ? AND channel = ? AND verified_at IS NULL
      `,
      now,
      userId,
      purpose,
      channel,
    );

    const code = String(crypto.randomInt(100000, 1000000));
    const salt = crypto.randomBytes(16).toString('hex');
    const otpHash = hashCode(code, salt);
    const expiresAt = new Date(Date.now() + this.options.ttlMinutes * 60_000).toISOString();

    await this.db.execute(
      `
        INSERT INTO otp_verifications (
          user_id, purpose, channel, target, otp_salt, otp_hash, expires_at, attempts, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?)
      `,
      userId,
      purpose,
      channel,
      target,
      salt,
      otpHash,
      expiresAt,
      now,
    );

    const useLiveSmtp = this.shouldUseLiveSmtp();
    await this.deliverOtp(channel, target, code, purpose, useLiveSmtp);

    const result: IssuedOtpResult = { channel, target, expiresAt };
    if (!useLiveSmtp && this.options.nodeEnv !== 'production') {
      result.devPreviewCode = code;
    }
    return result;
  }

  private shouldUseLiveSmtp(): boolean {
    const mode = this.options.emailDeliveryMode ?? 'auto';
    if (mode === 'sandbox') return false;
    if (mode === 'smtp' || this.options.otpMode === 'live') return true;
    return Boolean(this.options.emailService?.isConfigured);
  }

  async verifyOtp(userId: number, purpose: OtpPurpose, channel: OtpChannel, code: string): Promise<void> {
    const cleanCode = code.trim();
    if (!/^\d{6}$/.test(cleanCode)) {
      throw new OtpError(`Invalid ${channel} OTP format. Expected 6 digits.`, 400);
    }

    const row = await this.db.queryOne<OtpRecord>(
      `
        SELECT id, otp_salt, otp_hash, expires_at, attempts, verified_at, created_at
        FROM otp_verifications
        WHERE user_id = ? AND purpose = ? AND channel = ? AND verified_at IS NULL
        ORDER BY id DESC LIMIT 1
      `,
      userId,
      purpose,
      channel,
    );

    if (!row) {
      throw new OtpError(`No active ${channel} OTP found. Please request a new code.`, 400);
    }

    if (new Date(row.expires_at).getTime() <= Date.now()) {
      throw new OtpError(`${channel} OTP has expired. Please request a new code.`, 400);
    }

    if (row.attempts >= MAX_ATTEMPTS) {
      throw new OtpError(`Too many incorrect ${channel} OTP attempts. Please request a new code.`, 429);
    }

    const candidateHash = hashCode(cleanCode, row.otp_salt);
    const matches = crypto.timingSafeEqual(
      Buffer.from(candidateHash, 'hex'),
      Buffer.from(row.otp_hash, 'hex'),
    );

    if (!matches) {
      await this.db.execute(
        'UPDATE otp_verifications SET attempts = attempts + 1 WHERE id = ?',
        row.id,
      );
      const remaining = MAX_ATTEMPTS - (row.attempts + 1);
      throw new OtpError(
        remaining > 0
          ? `Incorrect ${channel} OTP. ${remaining} attempt(s) left.`
          : `Incorrect ${channel} OTP. Limit reached; request a new code.`,
        400,
      );
    }

    await this.db.execute('UPDATE otp_verifications SET verified_at = ? WHERE id = ?', nowIso(), row.id);
  }

  private async deliverOtp(
    _channel: OtpChannel,
    target: string,
    code: string,
    purpose: OtpPurpose,
    useLiveSmtp: boolean,
  ): Promise<void> {
    if (!useLiveSmtp) {
      if (this.options.nodeEnv !== 'test') {
        console.log(`[OTP SANDBOX][${purpose}][email] ${target} -> ${code}`);
      }
      return;
    }

    if (!this.options.emailService?.isConfigured) {
      throw new OtpError('Live SMTP settings are not configured on server.', 500);
    }

    await this.options.emailService.sendOtpEmail(
      target,
      code,
      purpose,
      this.options.ttlMinutes,
    );
  }
}

export class OtpError extends Error {
  constructor(
    message: string,
    public readonly statusCode: number,
  ) {
    super(message);
    this.name = 'OtpError';
  }
}
