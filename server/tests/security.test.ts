import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import type { DatabaseSync } from 'node:sqlite';
import type { Transporter } from 'nodemailer';
import { after, before, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { convertPlaceholdersToPostgres } from '../src/db/client.js';
import { openDatabase } from '../src/db/connection.js';
import { initializeSchema } from '../src/db/schema.js';
import { seedDefaults } from '../src/db/seed.js';
import { EmailService } from '../src/services/emailService.js';
import { OtpService } from '../src/services/otpService.js';

describe('Security, Pagination & Concurrency Hardening', () => {
  let server: http.Server;
  let db: DatabaseSync;
  let baseUrl = '';
  let tempDir = '';
  let superToken = '';

  before(async () => {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'vinay-sec-test-'));
    db = openDatabase(path.join(tempDir, 'sec.db'));
    await initializeSchema(db);
    await seedDefaults(db, {
      superAdminEmail: 'super@vinay.test',
      superAdminPhone: '+919999999999',
      superAdminPassword: 'DefaultPassword123',
    });

    const mockTransporter = {
      verify: async () => true,
      sendMail: async () => ({ messageId: 'sec-test-id' }),
    } as unknown as Transporter;
    const emailService = new EmailService({
      sendNotifications: true,
      customTransporter: mockTransporter,
    });

    const otpService = new OtpService(db, {
      otpMode: 'sandbox',
      emailDeliveryMode: 'sandbox',
      nodeEnv: 'test',
      ttlMinutes: 5,
      resendCooldownSeconds: 0,
      emailService,
    });

    const app = createApp({
      db,
      jwtSecret: 'test-jwt-secret-at-least-32-chars-long',
      otpService,
      emailService,
      verifyGoogleIdToken: async () => {
        throw new Error('Unused');
      },
      uploadDir: path.join(tempDir, 'uploads'),
      corsOrigins: ['https://app.vinayenterprises.com'],
      authRateLimitMax: 4,
      apiRateLimitMax: 200,
    });

    await new Promise<void>((resolve) => {
      server = app.listen(0, '127.0.0.1', () => {
        const addr = server.address() as { port: number };
        baseUrl = `http://127.0.0.1:${addr.port}`;
        resolve();
      });
    });

    // Log in & rotate bootstrap password so we have an active Super Admin token.
    const loginRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: 'super@vinay.test', password: 'DefaultPassword123' }),
    });
    const loginJson = (await loginRes.json()) as { token: string };
    superToken = loginJson.token;

    await fetch(`${baseUrl}/api/auth/change-password`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${superToken}`,
      },
      body: JSON.stringify({
        currentPassword: 'DefaultPassword123',
        newPassword: 'RotatedStrongPassword@2026',
      }),
    });
  });

  after(async () => {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    await db.close();
    fs.rmSync(tempDir, { recursive: true, force: true });
  });

  it('1. sets Helmet security headers on responses', async () => {
    const res = await fetch(`${baseUrl}/api/health`);
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(res.headers.get('x-frame-options'), 'SAMEORIGIN');
  });

  it('2. enforces strict CORS allowlist for browser origins', async () => {
    const allowed = await fetch(`${baseUrl}/api/health`, {
      headers: { Origin: 'https://app.vinayenterprises.com' },
    });
    assert.equal(allowed.status, 200);
    assert.equal(
      allowed.headers.get('access-control-allow-origin'),
      'https://app.vinayenterprises.com',
    );

    const blocked = await fetch(`${baseUrl}/api/health`, {
      headers: { Origin: 'https://evil-attacker.example' },
    });
    assert.equal(blocked.headers.get('access-control-allow-origin'), null);
  });

  it('3. rejects spoofed file extensions using magic-byte verification', async () => {
    const spoofedForm = new FormData();
    spoofedForm.append('title', 'Spoofed Binary Task');
    spoofedForm.append('priority', 'high');
    spoofedForm.append('categoryName', 'Sales');
    spoofedForm.append('dueDate', '2026-12-20');
    spoofedForm.append('dueTime', '17:00');
    // PE/EXE magic bytes ("MZ") disguised as a .pdf file
    spoofedForm.append(
      'attachments',
      new Blob([new Uint8Array([0x4d, 0x5a, 0x90, 0x00, 0x03])], { type: 'application/pdf' }),
      'malware.pdf',
    );

    const badRes = await fetch(`${baseUrl}/api/tasks`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${superToken}` },
      body: spoofedForm,
    });
    assert.equal(badRes.status, 400);
    const badJson = (await badRes.json()) as { error: string };
    assert.match(badJson.error, /magic bytes/i);

    // Valid %PDF- header succeeds
    const validForm = new FormData();
    validForm.append('title', 'Valid PDF Task');
    validForm.append('priority', 'medium');
    validForm.append('categoryName', 'Sales');
    validForm.append('dueDate', '2026-12-20');
    validForm.append('dueTime', '17:00');
    validForm.append(
      'attachments',
      new Blob(['%PDF-1.4\n1 0 obj\n<<>>\nendobj\n'], { type: 'application/pdf' }),
      'invoice.pdf',
    );

    const okRes = await fetch(`${baseUrl}/api/tasks`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${superToken}` },
      body: validForm,
    });
    assert.equal(okRes.status, 201);
  });

  it('4. paginates /api/tasks and /api/users and supports /api/users/assignees?q=', async () => {
    // Create 3 more tasks so we have 4 total tasks
    for (let i = 1; i <= 3; i++) {
      const r = await fetch(`${baseUrl}/api/tasks`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${superToken}`,
        },
        body: JSON.stringify({
          title: `Paginated Task ${i}`,
          priority: 'low',
          categoryName: 'Operations',
          dueDate: '2026-12-25',
          dueTime: '15:00',
        }),
      });
      assert.equal(r.status, 201);
    }

    const page1 = await fetch(`${baseUrl}/api/tasks?page=1&limit=2`, {
      headers: { Authorization: `Bearer ${superToken}` },
    });
    assert.equal(page1.status, 200);
    const p1Json = (await page1.json()) as {
      tasks: unknown[];
      pagination: { page: number; limit: number; total: number; totalPages: number; hasMore: boolean };
    };
    assert.equal(p1Json.tasks.length, 2);
    assert.equal(p1Json.pagination.total, 4);
    assert.equal(p1Json.pagination.totalPages, 2);
    assert.equal(p1Json.pagination.hasMore, true);

    const usersPage = await fetch(`${baseUrl}/api/users?page=1&limit=1`, {
      headers: { Authorization: `Bearer ${superToken}` },
    });
    assert.equal(usersPage.status, 200);
    const uJson = (await usersPage.json()) as { users: unknown[]; pagination: { page: number; limit: number } };
    assert.equal(uJson.users.length, 1);
    assert.equal(uJson.pagination.limit, 1);

    const assigneesRes = await fetch(`${baseUrl}/api/users/assignees?q=super`, {
      headers: { Authorization: `Bearer ${superToken}` },
    });
    assert.equal(assigneesRes.status, 200);
    const aJson = (await assigneesRes.json()) as { assignees: Array<{ email: string }> };
    assert.equal(aJson.assignees.length, 1);
    assert.equal(aJson.assignees[0].email, 'super@vinay.test');
  });

  it('5. handles 50 concurrent authenticated reads without errors', async () => {
    const requests = Array.from({ length: 50 }, (_, idx) =>
      fetch(`${baseUrl}${idx % 2 === 0 ? '/api/tasks?limit=20' : '/api/tasks/stats'}`, {
        headers: { Authorization: `Bearer ${superToken}` },
      }),
    );
    const responses = await Promise.all(requests);
    for (const res of responses) {
      assert.equal(res.status, 200);
    }
  });

  it('6. rate-limits brute-force login attempts with 429 Too Many Requests', async () => {
    // 1 login already occurred in before(); authRateLimitMax=4 allows 3 more, then blocks on the 5th.
    let saw429 = false;
    for (let i = 0; i < 6; i++) {
      const res = await fetch(`${baseUrl}/api/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ identifier: 'super@vinay.test', password: 'WrongPassword' }),
      });
      if (res.status === 429) {
        saw429 = true;
        break;
      }
    }
    assert.equal(saw429, true);
  });

  it('7. reports DB & SMTP readiness in /api/health, enables SQLite WAL+busy_timeout, and allows Super Admin SMTP check', async () => {
    const busyRow = (await db.queryOne<{ timeout?: number; busy_timeout?: number }>(
      'PRAGMA busy_timeout;',
    ))!;
    assert.equal(busyRow.timeout ?? busyRow.busy_timeout, 5000);
    const journalRow = (await db.queryOne<{ journal_mode: string }>('PRAGMA journal_mode;'))!;
    assert.equal(journalRow.journal_mode.toLowerCase(), 'wal');

    const healthRes = await fetch(`${baseUrl}/api/health`);
    assert.equal(healthRes.status, 200);
    const healthJson = (await healthRes.json()) as {
      status: string;
      db: string;
      smtpConfigured: boolean;
    };
    assert.equal(healthJson.status, 'ok');
    assert.equal(healthJson.db, 'sqlite');
    assert.equal(healthJson.smtpConfigured, true);

    const smtpRes = await fetch(`${baseUrl}/api/auth/test-smtp`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${superToken}`,
      },
      body: JSON.stringify({ to: 'infra@vinay.test' }),
    });
    assert.equal(smtpRes.status, 200);
    const smtpJson = (await smtpRes.json()) as { ok: boolean; to: string };
    assert.equal(smtpJson.ok, true);
    assert.equal(smtpJson.to, 'infra@vinay.test');
  });

  it('8. translates ? placeholders to PostgreSQL $1..$n without touching string literals', () => {
    const sql = "SELECT * FROM users WHERE email = ? AND note = 'is?ok' AND id = ?";
    assert.equal(
      convertPlaceholdersToPostgres(sql),
      "SELECT * FROM users WHERE email = $1 AND note = 'is?ok' AND id = $2",
    );
  });
});
