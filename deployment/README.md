# API deployment checklist

The API and web app are served from the same Node service. The container builds the frontend, runs the API as an unprivileged user, and exposes `/api/health` for database-aware health checks.

## Required runtime environment

- `DATABASE_URL`: managed PostgreSQL connection string.
- `SESSION_SECRET`: at least 32 random bytes.
- `APP_ORIGIN`: exact HTTPS origin serving this app (no path).
- `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`: server-side only; use Razorpay test keys until end-to-end verification is complete.
- `PORT`: supplied by the hosting service.

Apply `server/schema.sql` once to the production database before routing traffic. Configure a Razorpay webhook for `POST /api/v1/payments/webhook`, including `payment.captured`. Verify `/api/health` returns HTTP 200 after the database is reachable. Configure TLS at the host, backups and database retention, and alerting before accepting real member data or money.

Build locally with `docker build -t ncr-billionaire .`. No provider-specific blueprint is checked in because resource sizing and recurring spend must match the selected host and approved budget.
