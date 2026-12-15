import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { openDatabase } from '../src/db/connection.js';
import { initializeSchema } from '../src/db/schema.js';
import { seedDefaults } from '../src/db/seed.js';
import { OtpService } from '../src/services/otpService.js';

let server: http.Server;
let baseUrl = '';
let tempDir = '';
let db: ReturnType<typeof openDatabase>;

async function jsonReq<T = any>(
  route: string,
  options: { method?: string; token?: string; body?: unknown } = {},
): Promise<{ status: number; data: T }> {
  const headers: Record<string, string> = {};
  if (options.token) headers.Authorization = `Bearer ${options.token}`;
  if (options.body !== undefined) headers['Content-Type'] = 'application/json';

  const res = await fetch(`${baseUrl}${route}`, {
    method: options.method ?? 'GET',
    headers,
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });
  const text = await res.text();
  const data = text ? (JSON.parse(text) as T) : ({} as T);
  return { status: res.status, data };
}

describe('Vinay Enterprises Task Manager Backend API', () => {
  let superToken = '';
  let adminUserId = 0;
  let adminToken = '';
  let workerUserId = 0;
  let workerToken = '';
  let unassignedTaskId = 0;
  let assignedTaskId = 0;
  let attachmentId = 0;

  before(async () => {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'vinay-task-test-'));
    db = openDatabase(path.join(tempDir, 'test.db'));
    await initializeSchema(db);
    await seedDefaults(db, {
      superAdminEmail: 'super@vinay.test',
      superAdminPhone: '+919999999999',
      superAdminPassword: 'DefaultPassword123',
    });

    const otpService = new OtpService(db, {
      otpMode: 'sandbox',
      nodeEnv: 'test',
      ttlMinutes: 5,
      resendCooldownSeconds: 0,
    });

    const app = createApp({
      db,
      jwtSecret: 'test-secret-key',
      otpService,
      uploadDir: path.join(tempDir, 'uploads'),
      verifyGoogleIdToken: async (idToken: string) => {
        if (idToken === 'valid-google-token') {
          return {
            sub: 'google-sub-101',
            email: 'google.staff@vinay.test',
            name: 'Google Staff',
            emailVerified: true,
          };
        }
        throw new Error('Invalid Google ID token');
      },
    });

    server = app.listen(0);
    await new Promise<void>((resolve) => server.once('listening', resolve));
    const addr = server.address() as { port: number };
    baseUrl = `http://127.0.0.1:${addr.port}`;
  });

  after(async () => {
    await new Promise<void>((resolve, reject) =>
      server.close((err) => (err ? reject(err) : resolve())),
    );
    await db.close();
    fs.rmSync(tempDir, { recursive: true, force: true });
  });

  it('1. enforces first-login password change for default Super Admin', async () => {
    const login = await jsonReq('/api/auth/login', {
      method: 'POST',
      body: { identifier: 'super@vinay.test', password: 'DefaultPassword123' },
    });
    assert.equal(login.status, 200);
    assert.equal(login.data.user.role, 'super_admin');
    assert.equal(login.data.user.mustChangePassword, true);
    superToken = login.data.token;

    const blocked = await jsonReq('/api/tasks', { token: superToken });
    assert.equal(blocked.status, 403);
    assert.equal(blocked.data.code, 'PASSWORD_CHANGE_REQUIRED');

    const samePassword = await jsonReq('/api/auth/change-password', {
      method: 'POST',
      token: superToken,
      body: { currentPassword: 'DefaultPassword123', newPassword: 'DefaultPassword123' },
    });
    assert.equal(samePassword.status, 400);

    const changed = await jsonReq('/api/auth/change-password', {
      method: 'POST',
      token: superToken,
      body: { currentPassword: 'DefaultPassword123', newPassword: 'StrongVinayPassword@2026' },
    });
    assert.equal(changed.status, 200);
    assert.equal(changed.data.user.mustChangePassword, false);

    const allowed = await jsonReq('/api/tasks', { token: superToken });
    assert.equal(allowed.status, 200);
  });

  it('2. registers users via Email OTP and keeps all base users equal', async () => {
    const regA = await jsonReq('/api/auth/register', {
      method: 'POST',
      body: {
        name: 'Amit Sales Lead',
        email: 'amit@vinay.test',
        phone: '9876543210',
        password: 'Password@123',
        department: 'Sales',
      },
    });
    assert.equal(regA.status, 201);
    adminUserId = regA.data.userId;

    // Login fails until Email OTP is verified.
    const unverifiedLogin = await jsonReq('/api/auth/login', {
      method: 'POST',
      body: { identifier: 'amit@vinay.test', password: 'Password@123' },
    });
    assert.equal(unverifiedLogin.status, 403);
    assert.equal(unverifiedLogin.data.code, 'OTP_VERIFICATION_REQUIRED');

    // Verify wrong OTP fails cleanly.
    const wrongOtp = await jsonReq('/api/auth/verify-otp', {
      method: 'POST',
      body: { userId: adminUserId, emailCode: '000000' },
    });
    assert.equal(wrongOtp.status, 400);

    // Verify Email OTP activates account and returns access token.
    const verifyEmail = await jsonReq('/api/auth/verify-otp', {
      method: 'POST',
      body: { userId: adminUserId, emailCode: unverifiedLogin.data.sandboxOtp },
    });
    assert.equal(verifyEmail.status, 200);
    assert.equal(verifyEmail.data.verified, true);
    assert.equal(verifyEmail.data.emailVerified, true);
    assert.equal(verifyEmail.data.user.role, 'user');
    assert.equal(verifyEmail.data.user.canAddTask, false);
    assert.equal(verifyEmail.data.user.canAssignTask, false);
    adminToken = verifyEmail.data.token;

    // Register User B (worker)
    const regB = await jsonReq('/api/auth/register', {
      method: 'POST',
      body: {
        name: 'Riya Dispatch',
        email: 'riya@vinay.test',
        phone: '9876500002',
        password: 'Password@123',
        department: 'Dispatch',
      },
    });
    assert.equal(regB.status, 201);
    workerUserId = regB.data.userId;
    const verifyB = await jsonReq('/api/auth/verify-otp', {
      method: 'POST',
      body: {
        userId: workerUserId,
        emailCode: regB.data.sandboxOtp,
      },
    });
    assert.equal(verifyB.status, 200);
    assert.equal(verifyB.data.verified, true);
    workerToken = verifyB.data.token;
  });

  it('3. handles Google Sign-In directly & Forgot Password via Email OTP', async () => {
    const g1 = await jsonReq('/api/auth/google', {
      method: 'POST',
      body: { idToken: 'valid-google-token' },
    });
    assert.equal(g1.status, 200);
    assert.ok(g1.data.token);
    assert.equal(g1.data.user.emailVerified, true);

    // Forgot password flow sends OTP to registered email.
    const fpReq = await jsonReq('/api/auth/forgot-password/request', {
      method: 'POST',
      body: { identifier: g1.data.user.email },
    });
    assert.equal(fpReq.status, 200);
    assert.equal(fpReq.data.channel, 'email');

    const fpReset = await jsonReq('/api/auth/forgot-password/reset', {
      method: 'POST',
      body: {
        userId: fpReq.data.userId,
        channel: fpReq.data.channel,
        code: fpReq.data.sandboxOtp,
        newPassword: 'ResetPassword@99',
      },
    });
    assert.equal(fpReset.status, 200);

    const loginAfterReset = await jsonReq('/api/auth/login', {
      method: 'POST',
      body: { identifier: 'google.staff@vinay.test', password: 'ResetPassword@99' },
    });
    assert.equal(loginAfterReset.status, 200);
  });

  it('4. enforces Super Admin promotion and the two Admin permissions (1, 2, or both)', async () => {
    // Super Admin sees all users' data
    const usersList = await jsonReq('/api/users', { token: superToken });
    assert.equal(usersList.status, 200);
    assert.equal(usersList.data.users.length, 4);

    // Promote Amit to Admin with ONLY Permission 1 (Add Task = true, Assign Task = false)
    const perm1Only = await jsonReq(`/api/users/${adminUserId}/role-permissions`, {
      method: 'PATCH',
      token: superToken,
      body: { role: 'admin', canAddTask: true, canAssignTask: false },
    });
    assert.equal(perm1Only.status, 200);
    assert.equal(perm1Only.data.user.role, 'admin');
    assert.equal(perm1Only.data.user.canAddTask, true);
    assert.equal(perm1Only.data.user.canAssignTask, false);

    // Amit tries creating + assigning in one request -> blocked (403)
    const blockedAssignOnCreate = await jsonReq('/api/tasks', {
      method: 'POST',
      token: adminToken,
      body: {
        title: 'Call Distributor',
        description: 'Confirm order volume',
        priority: 'high',
        categoryName: 'Sales',
        dueDate: '2026-12-15',
        dueTime: '17:00',
        assignedTo: workerUserId,
      },
    });
    assert.equal(blockedAssignOnCreate.status, 403);

    // Amit creates an unassigned task -> allowed (201)
    const createUnassigned = await jsonReq('/api/tasks', {
      method: 'POST',
      token: adminToken,
      body: {
        title: 'Monthly Sales Sheet',
        description: 'Prepare Q4 sheet',
        priority: 'medium',
        categoryName: 'Sales',
        dueDate: '2026-12-15',
        dueTime: '18:30',
      },
    });
    assert.equal(createUnassigned.status, 201);
    unassignedTaskId = createUnassigned.data.task.id;

    // Switch Amit to ONLY Permission 2 (Add Task = false, Assign Task = true)
    await jsonReq(`/api/users/${adminUserId}/role-permissions`, {
      method: 'PATCH',
      token: superToken,
      body: { role: 'admin', canAddTask: false, canAssignTask: true },
    });

    const blockedAdd = await jsonReq('/api/tasks', {
      method: 'POST',
      token: adminToken,
      body: {
        title: 'Should Fail',
        priority: 'low',
        categoryName: 'Sales',
        dueDate: '2026-12-16',
        dueTime: '12:00',
      },
    });
    assert.equal(blockedAdd.status, 403);

    // Amit CAN assign the existing unassigned task
    const assignExisting = await jsonReq(`/api/tasks/${unassignedTaskId}/assign`, {
      method: 'PATCH',
      token: adminToken,
      body: { assignedTo: workerUserId },
    });
    assert.equal(assignExisting.status, 200);
    assert.equal(assignExisting.data.task.assignedTo, workerUserId);

    // Grant Amit BOTH permissions
    await jsonReq(`/api/users/${adminUserId}/role-permissions`, {
      method: 'PATCH',
      token: superToken,
      body: { role: 'admin', canAddTask: true, canAssignTask: true },
    });
  });

  it('5. creates tasks with Hybrid Category + Attachment, completes as User, soft-deletes & restores', async () => {
    // Multipart task creation with custom hybrid category + PDF attachment
    const form = new FormData();
    form.append('title', 'Submit Tender Quotation');
    form.append('description', 'Upload signed quotation for Vinay Enterprises client');
    form.append('priority', 'urgent');
    form.append('categoryName', 'Tender Follow-up');
    form.append('dueDate', '2026-12-20');
    form.append('dueTime', '14:30');
    form.append('assignedTo', String(workerUserId));
    form.append(
      'attachments',
      new Blob(['%PDF-1.4 fake tender document content'], { type: 'application/pdf' }),
      'tender-quote.pdf',
    );

    const createdRes = await fetch(`${baseUrl}/api/tasks`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: form,
    });
    assert.equal(createdRes.status, 201);
    const createdData = (await createdRes.json()) as any;
    assignedTaskId = createdData.task.id;
    assert.equal(createdData.task.categoryName, 'Tender Follow-up');
    assert.equal(createdData.task.attachmentCount, 1);

    // Verify Hybrid Category persisted case-insensitively
    const catsRes = await jsonReq('/api/categories', { token: adminToken });
    const tenderCats = catsRes.data.categories.filter(
      (c: any) => c.name.toLowerCase() === 'tender follow-up',
    );
    assert.equal(tenderCats.length, 1);

    // Worker views task detail & downloads attachment
    const detailRes = await jsonReq(`/api/tasks/${assignedTaskId}`, { token: workerToken });
    assert.equal(detailRes.status, 200);
    attachmentId = detailRes.data.attachments[0].id;

    const dlRes = await fetch(
      `${baseUrl}/api/tasks/${assignedTaskId}/attachments/${attachmentId}/download`,
      { headers: { Authorization: `Bearer ${workerToken}` } },
    );
    assert.equal(dlRes.status, 200);
    assert.ok((await dlRes.text()).includes('fake tender document'));

    // Worker cannot delete an attachment; Admin can delete it when editing
    const workerDelAtt = await jsonReq(
      `/api/tasks/${assignedTaskId}/attachments/${attachmentId}`,
      { method: 'DELETE', token: workerToken },
    );
    assert.equal(workerDelAtt.status, 403);

    const adminDelAtt = await jsonReq(
      `/api/tasks/${assignedTaskId}/attachments/${attachmentId}`,
      { method: 'DELETE', token: adminToken },
    );
    assert.equal(adminDelAtt.status, 200);

    const afterDelDetail = await jsonReq(`/api/tasks/${assignedTaskId}`, { token: adminToken });
    assert.equal(afterDelDetail.data.attachments.length, 0);

    // Worker cannot create, assign, or delete tasks
    const userTryDelete = await jsonReq(`/api/tasks/${assignedTaskId}`, {
      method: 'DELETE',
      token: workerToken,
    });
    assert.equal(userTryDelete.status, 403);

    // Worker marks task Complete
    const completeRes = await jsonReq(`/api/tasks/${assignedTaskId}/status`, {
      method: 'PATCH',
      token: workerToken,
      body: { status: 'completed', completionNote: 'Submitted before deadline' },
    });
    assert.equal(completeRes.status, 200);
    assert.equal(completeRes.data.task.status, 'completed');
    assert.equal(completeRes.data.task.completionNote, 'Submitted before deadline');

    // Admin deletes the earlier task -> moves to Trash (visible to Super Admin only)
    const delRes = await jsonReq(`/api/tasks/${unassignedTaskId}`, {
      method: 'DELETE',
      token: adminToken,
    });
    assert.equal(delRes.status, 200);

    const adminActive = await jsonReq('/api/tasks', { token: adminToken });
    assert.equal(adminActive.data.tasks.some((t: any) => t.id === unassignedTaskId), false);

    const superTrash = await jsonReq('/api/tasks?onlyDeleted=true', { token: superToken });
    assert.equal(superTrash.data.tasks.some((t: any) => t.id === unassignedTaskId), true);

    // Super Admin restores & checks audit log + CSV export
    const restoreRes = await jsonReq(`/api/tasks/${unassignedTaskId}/restore`, {
      method: 'POST',
      token: superToken,
    });
    assert.equal(restoreRes.status, 200);

    const auditRes = await jsonReq('/api/audit-logs', { token: superToken });
    assert.equal(auditRes.status, 200);
    assert.ok(auditRes.data.logs.length >= 5);

    const csvRes = await fetch(`${baseUrl}/api/tasks/export/csv`, {
      headers: { Authorization: `Bearer ${superToken}` },
    });
    assert.equal(csvRes.status, 200);
    const csvText = await csvRes.text();
    assert.ok(csvText.includes('Submit Tender Quotation'));
  });
});
