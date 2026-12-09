import nodemailer, { Transporter } from 'nodemailer';
import { OtpPurpose } from '../types.js';

export interface SmtpConfig {
  host: string;
  port: number;
  secure?: 'auto' | 'true' | 'false';
  tlsRejectUnauthorized?: boolean;
  user: string;
  pass: string;
  from: string;
}

export interface EmailServiceOptions {
  smtp?: SmtpConfig;
  sendNotifications?: boolean;
  customTransporter?: Transporter;
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Pooled SMTP email delivery service for OTP verification and workspace notifications. */
export class EmailService {
  private readonly transporter: Transporter | null;
  private readonly from: string;
  readonly sendNotifications: boolean;

  constructor(options: EmailServiceOptions = {}) {
    const smtp = options.smtp;
    this.from = smtp?.from || 'Vinay Enterprises <no-reply@vinayenterprises.com>';
    this.sendNotifications = options.sendNotifications ?? true;

    if (options.customTransporter) {
      this.transporter = options.customTransporter;
    } else if (smtp?.host && smtp.user && smtp.pass) {
      const useSecure =
        smtp.secure === 'true' ? true : smtp.secure === 'false' ? false : smtp.port === 465;
      this.transporter = nodemailer.createTransport({
        pool: true,
        maxConnections: 5,
        host: smtp.host,
        port: smtp.port,
        secure: useSecure,
        tls: {
          rejectUnauthorized: smtp.tlsRejectUnauthorized ?? true,
        },
        auth: { user: smtp.user, pass: smtp.pass },
      });
    } else {
      this.transporter = null;
    }
  }

  get isConfigured(): boolean {
    return this.transporter !== null;
  }

  async verifyConnection(): Promise<boolean> {
    if (!this.transporter) return false;
    try {
      await this.transporter.verify();
      return true;
    } catch (err) {
      console.error('SMTP verification failed:', err);
      return false;
    }
  }

  async sendOtpEmail(
    to: string,
    code: string,
    purpose: OtpPurpose,
    ttlMinutes: number,
  ): Promise<void> {
    if (!this.transporter) {
      throw new Error('Live SMTP settings are not configured on server.');
    }

    const actionLabel =
      purpose === 'password_reset' ? 'Password Reset' : 'Account Verification';
    const subject = `Vinay Enterprises — ${actionLabel} OTP (${code})`;
    const text =
      `Your Vinay Enterprises ${actionLabel.toLowerCase()} OTP is ${code}.\n` +
      `It expires in ${ttlMinutes} minutes. If you did not request this, please ignore this email.`;
    const html = `
      <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; border: 1px solid #e2e8f0; border-radius: 10px; overflow: hidden;">
        <div style="background: #15803d; color: #ffffff; padding: 16px 20px;">
          <h2 style="margin: 0; font-size: 18px;">Vinay Enterprises Task Manager</h2>
        </div>
        <div style="padding: 20px; color: #111827;">
          <p style="margin: 0 0 12px;">Use the following 6-digit code for <strong>${escapeHtml(actionLabel)}</strong>:</p>
          <div style="font-size: 28px; font-weight: 800; letter-spacing: 6px; padding: 12px 16px; background: #f0fdf4; border: 1px solid #bbf7d0; border-radius: 8px; display: inline-block; color: #15803d;">
            ${escapeHtml(code)}
          </div>
          <p style="margin: 16px 0 0; font-size: 13px; color: #4b5563;">
            This code expires in <strong>${ttlMinutes} minutes</strong>. Never share your OTP with anyone.
          </p>
        </div>
      </div>
    `;

    await this.transporter.sendMail({
      from: this.from,
      to,
      subject,
      text,
      html,
    });
  }

  async sendNotificationEmail(
    to: string,
    recipientName: string,
    title: string,
    message: string,
  ): Promise<void> {
    if (!this.transporter || !this.sendNotifications) return;

    const subject = `Vinay Enterprises — ${title}`;
    const text = `Hi ${recipientName},\n\n${message}\n\n— Vinay Enterprises Task Manager`;
    const html = `
      <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; border: 1px solid #e2e8f0; border-radius: 10px; overflow: hidden;">
        <div style="background: #15803d; color: #ffffff; padding: 14px 20px;">
          <h2 style="margin: 0; font-size: 16px;">Vinay Enterprises Task Manager</h2>
        </div>
        <div style="padding: 20px; color: #111827;">
          <p style="margin: 0 0 8px;">Hi ${escapeHtml(recipientName)},</p>
          <h3 style="margin: 0 0 8px; font-size: 16px; color: #15803d;">${escapeHtml(title)}</h3>
          <p style="margin: 0; font-size: 14px; line-height: 1.5;">${escapeHtml(message)}</p>
        </div>
      </div>
    `;

    await this.transporter.sendMail({
      from: this.from,
      to,
      subject,
      text,
      html,
    });
  }
}
