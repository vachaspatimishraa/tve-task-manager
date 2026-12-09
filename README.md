<div align="center">

<img src="client_flutter/assets/images/tve_logo.png" alt="TVE Task Manager Logo" width="88" />

# TVE Task Manager

**Role-Based Task, Document & Operations Management System for Vinay Enterprises**

*Multi-platform Flutter Client (Android · iOS · iPad · Web · Linux · macOS · Windows) + Hardened Node.js/TypeScript REST API*

</div>

---

## Key Capabilities

### Role-Based Access Control (RBAC)
- **Super Admin:** Full visibility across all users, tasks, audit trails, category library, and soft-deleted Trash (restore or permanently purge). Can promote/demote Admins and toggle individual `Add Task` and `Assign Task` permissions.
- **Admin:** Delegated operational control strictly governed by live Super Admin permission flags (`Add Task`, `Assign Task`, or both) plus document management and status updates.
- **User (Staff):** Equal base permissions across departments — view assigned work, download task documents, upload completion proofs with notes, post comments, and receive live ringing alerts.

### Authentication & Email Verification (SMTP)
- Email/Phone + Password login (`bcryptjs` password hashing, `JWT` session auth).
- **Email OTP verification** for employee registration and Forgot Password recovery using pooled **SMTP** (`nodemailer`), removing external SMS dependencies.
- **Google Sign-In** support (`google-auth-library` token verification).
- Mandatory bootstrap password rotation before workspace access on first Super Admin sign-in.

### Workspace & Operations
- **Interactive KPI Dashboard:** Clickable summary cards (`Total`, `Pending`, `In Progress`, `Completed`, `Overdue`, `Due Today`, `Unassigned`, `In Trash`) that jump directly to the filtered Tasks view, plus category and employee workload breakdowns.
- **Fast Search & Hybrid Selectors:** Searchable category selector with inline creation and fast searchable employee assignment dropdown (by name, phone, or department).
- **Document Tracking:** Upload/delete task attachments and completion proofs (`PDF`, `DOC/DOCX`, `XLS/XLSX`, `CSV`, `TXT`, `PNG/JPG/WEBP`) with magic-byte verification, path-traversal protection, and CSV export.
- **Live Ringing Notifications:** Periodic polling and app-resume sync trigger high-priority OS notifications with sound and vibration on Android and desktop alerts.
- **Responsive Across All Aspect Ratios:** Adaptive navigation (`NavigationBar` -> compact `NavigationRail` -> extended `NavigationRail`) and overflow-safe layouts tested down to `1/7` screen strips (`240px`), `1/4` quadrants, `1/2` split screens, phones, tablets/iPads, laptops, and desktop/web monitors, with system-aware Light & Dark themes.

### Backend Security & Deployment Readiness
- `helmet` security headers, strict `CORS_ORIGINS` allowlist, and `express-rate-limit` brute-force protection.
- Paginated endpoints (`/api/tasks`, `/api/users`, `/api/users/assignees`, `/api/audit-logs`) with SQLite composite indexes.
- Hardened SQLite (`WAL`, `busy_timeout = 5000`, `synchronous = NORMAL`), graceful `SIGINT`/`SIGTERM` shutdown, online `VACUUM INTO` backup script ([backup-db.sh](server/scripts/backup-db.sh)), and `POST /api/auth/test-smtp` health check.
- Dual deployment support for **Docker Compose** and **bare-metal Linux (`systemd` + Nginx)** documented in [DEPLOY.md](DEPLOY.md).

---

## Repository Layout

```text
├── server/                 # Node.js + TypeScript + Express + node:sqlite API
│   ├── src/                # Routes, auth/rate-limit middleware, Email/OTP services, DB setup
│   ├── scripts/            # Online SQLite backup script (backup-db.sh)
│   ├── tests/              # Integration, SMTP email, security & concurrency tests
│   ├── Dockerfile          # Multi-stage non-root container build
│   └── .env.production.example
├── client_flutter/         # Cross-platform Flutter app (Android, iOS, Web, Linux, macOS, Windows)
├── deploy/                 # Nginx (Docker & host) configs and systemd service unit
├── docker-compose.yml      # Production API + Nginx reverse proxy stack
└── DEPLOY.md               # Step-by-step infrastructure deployment runbook
```

---

## Local Development

### 1. Start the Backend API
```bash
cd server
npm install
cp .env.example .env
npm run dev
```
- API runs at `http://0.0.0.0:4000` (health check: `GET /api/health`).
- Configure `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, and `SMTP_FROM` in `server/.env` for live Email OTPs (or set `OTP_MODE=sandbox` and `EMAIL_DELIVERY_MODE=sandbox` for offline local testing).
- Default local Super Admin bootstrap credentials are configured via `SUPER_ADMIN_EMAIL` / `SUPER_ADMIN_PASSWORD` in `server/.env` (password change enforced on first login).

### 2. Run the Flutter Client
```bash
cd client_flutter
flutter pub get
flutter run -d linux   # or android / macos / windows / chrome
```
For physical Android devices connected over USB to a local server:
```bash
adb reverse tcp:4000 tcp:4000
flutter run --dart-define=API_URL=http://127.0.0.1:4000
```

---

## Verification

```bash
# Backend TypeScript build + 14 automated API, SMTP & security tests
cd server && npm run build && npm test

# Flutter static analysis + 7 widget/responsive/notification tests
cd client_flutter && flutter analyze && flutter test
```

For production deployment with Docker Compose or bare-metal Linux (`systemd` + Nginx + TLS + backups), follow [DEPLOY.md](DEPLOY.md).
