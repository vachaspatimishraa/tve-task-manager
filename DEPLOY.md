# Infrastructure Deployment Guide — Vinay Enterprises Task Manager

This repository supports **both** containerized (**Docker Compose**) and bare-metal (**Node.js + systemd + Nginx**) deployments.

---

## 1. Prerequisites (Both Deployment Modes)
- Linux server (Ubuntu 22.04/24.04 or Debian 12+ recommended) with outbound SMTP access (`587`/`465`/`25`).
- Node.js **22 LTS** (if deploying bare-metal) or **Docker + Docker Compose v2** (if deploying with Docker).
- Domain pointed to the server with HTTPS/TLS via Nginx + Certbot or your company load balancer.

---

## 2. Configure Production Secrets & Your SMTP Server
1. Copy the production template:
   ```bash
   cp server/.env.production.example server/.env.production
   chmod 600 server/.env.production
   ```
2. Edit `server/.env.production`:
   - `JWT_SECRET`: generate a strong secret with `openssl rand -hex 32`.
   - `CORS_ORIGINS`: comma-separated web domain(s), e.g. `https://tasks.vinayenterprises.com`.
   - `SUPER_ADMIN_PASSWORD`: strong initial password (Super Admin is still forced to rotate on first login).
   - **SMTP Server Settings** (add your company/relay SMTP details):
     ```env
     OTP_MODE=live
     EMAIL_DELIVERY_MODE=smtp
     SMTP_HOST=smtp.yourcompany.com
     SMTP_PORT=587
     SMTP_SECURE=auto
     SMTP_TLS_REJECT_UNAUTHORIZED=true
     SMTP_USER=no-reply@yourcompany.com
     SMTP_PASS=YOUR_SMTP_PASSWORD
     SMTP_FROM="Vinay Enterprises <no-reply@yourcompany.com>"
     SMTP_SEND_NOTIFICATIONS=true
     ```
     > **Startup fail-safe:** In `NODE_ENV=production`, the API intentionally refuses to start if `JWT_SECRET` is weak/default, `CORS_ORIGINS` is empty, or `SMTP_HOST`/`SMTP_USER`/`SMTP_PASS` are missing.

---

## 3A. Option A — Deploy with Docker Compose
```bash
docker compose up -d --build
```
- Data & uploads persist in Docker named volumes `vinay_db_data` (`/app/data`) and `vinay_uploads` (`/app/uploads`).
- Optional Flutter Web UI: build with `flutter build web --dart-define=API_URL=https://tasks.vinayenterprises.com` and uncomment the static volume mount in `docker-compose.yml`.

---

## 3B. Option B — Deploy Bare-Metal (Node.js 22 + systemd + Nginx)
1. Install dependencies & compile TypeScript:
   ```bash
   sudo mkdir -p /opt/vinay-task-manager
   sudo cp -r . /opt/vinay-task-manager/
   cd /opt/vinay-task-manager/server
   npm ci && npm run build && npm prune --omit=dev
   ```
2. Create dedicated service user & install systemd unit:
   ```bash
   sudo useradd --system --home /opt/vinay-task-manager --shell /usr/sbin/nologin vinay || true
   sudo chown -R vinay:vinay /opt/vinay-task-manager/server
   sudo chmod 600 /opt/vinay-task-manager/server/.env.production
   sudo cp /opt/vinay-task-manager/deploy/vinay-task-manager.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now vinay-task-manager
   ```
3. Configure Nginx & HTTPS:
   ```bash
   sudo cp /opt/vinay-task-manager/deploy/nginx-host.conf /etc/nginx/sites-available/vinay-task-manager
   sudo ln -sf /etc/nginx/sites-available/vinay-task-manager /etc/nginx/sites-enabled/
   sudo nginx -t && sudo systemctl reload nginx
   sudo certbot --nginx -d tasks.vinayenterprises.com
   ```

---

## 4. Verify Health & SMTP After Deploying
1. **Health & DB check:**
   ```bash
   curl -s https://tasks.vinayenterprises.com/api/health
   # Expect: {"status":"ok","company":"Vinay Enterprises","db":"ok","smtpConfigured":true,...}
   ```
2. **Test SMTP live (Super Admin only):**
   Log in as Super Admin, rotate the bootstrap password, then call:
   ```bash
   curl -X POST https://tasks.vinayenterprises.com/api/auth/test-smtp \
     -H "Authorization: Bearer <SUPER_ADMIN_JWT>" \
     -H "Content-Type: application/json" \
     -d '{"to":"infra-admin@yourcompany.com"}'
   ```

---

## 5. Automated Database Backups
Use the included online SQLite backup script (`VACUUM INTO`, safe under live WAL traffic, 14-day retention):
- **Bare-metal:**
  ```bash
  0 2 * * * /opt/vinay-task-manager/server/scripts/backup-db.sh >> /var/log/vinay-backup.log 2>&1
  ```
- **Docker:**
  ```bash
  0 2 * * * docker exec vinay-task-manager-api /app/scripts/backup-db.sh >> /var/log/vinay-backup.log 2>&1
  ```
