import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import type { Transporter } from 'nodemailer';
import { openDatabase } from '../src/db/connection.js';
import { initializeSchema } from '../src/db/schema.js';
import { seedDefaults } from '../src/db/seed.js';
import { EmailService } from '../src/services/emailService.js';
import { OtpService } from '../src/services/otpService.js';

describe('SMTP Email & Email-Only OTP Service', () => {
  it('1. sends formatted HTML + text OTP and notification emails through pooled transporter', async () => {
    const sent: Array<Record<string, unknown>> = [];
    const mockTransporter = {
      verify: async () => true,
      sendMail: async (mail: Record<string, unknown>) => {
        sent.push(mail);
        return { messageId: 'mock-id' };
      },
    } as unknown as Transporter;

    const emailService = new EmailService({
      smtp: {
        host: 'smtp.example.com',
        port: 587,
        user: 'mailer@vinayenterprises.com',
        pass: 'secret',
        from: 'Vinay Enterprises <no-reply@vinayenterprises.com>',
      },
      sendNotifications: true,
      customTransporter: mockTransporter,
    });

    assert.equal(emailService.isConfigured, true);
    assert.equal(await emailService.verifyConnection(), true);

    await emailService.sendOtpEmail('staff@vinay.test', '654321', 'signup', 5);
    await emailService.sendNotificationEmail(
      'staff@vinay.test',
      'Amit',
      'Task Assigned to You',
      'Prepare dispatch challan #42.',
    );

    assert.equal(sent.length, 2);
    assert.match(String(sent[0].subject), /654321/);
    assert.match(String(sent[0].html), /654321/);
    assert.match(String(sent[0].text), /654321/);
    assert.match(String(sent[1].subject), /Task Assigned to You/);
    assert.match(String(sent[1].html), /Amit/);
  });

  it('2. OtpService delivers live Email OTP via EmailService and omits devPreviewCode', async () => {
    const sent: Array<Record<string, unknown>> = [];
    const mockTransporter = {
      verify: async () => true,
      sendMail: async (mail: Record<string, unknown>) => {
        sent.push(mail);
        return { messageId: 'mock-otp-id' };
      },
    } as unknown as Transporter;

    const db = openDatabase(':memory:');
    await initializeSchema(db);
    await seedDefaults(db);

    const emailService = new EmailService({ customTransporter: mockTransporter });
    const otpService = new OtpService(db, {
      otpMode: 'live',
      emailDeliveryMode: 'smtp',
      nodeEnv: 'development',
      ttlMinutes: 5,
      resendCooldownSeconds: 0,
      emailService,
    });

    const issued = await otpService.issueOtp(1, 'signup', 'email', 'user@vinay.test', false);
    assert.equal(issued.channel, 'email');
    assert.equal(issued.devPreviewCode, undefined);
    assert.equal(sent.length, 1);
    assert.equal(sent[0].to, 'user@vinay.test');
  });
});
