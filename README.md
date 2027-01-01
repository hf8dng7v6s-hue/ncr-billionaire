# NCR BILLIONAIRE

A black and gold membership platform for the NCR region.

## Features
- Gold membership: ₹25,000; Platinum membership: ₹1,00,000.
- Registration, login, editable member profiles, and a consent-based public directory.
- Razorpay orders are created server-side. Payment is not marked complete until the signature or webhook is verified.
- Admin review controls membership verification. A payment or registration alone never means a member is verified.
- PostgreSQL-backed API and schema, designed to serve a future iOS client through versioned JSON endpoints.

## Run
```sh
npm install
cp .env.example .env
npm run dev
```

The web interface can be previewed without a database. API and payment operations require PostgreSQL and server-side Razorpay credentials. Never put `RAZORPAY_KEY_SECRET`, `DATABASE_URL`, or `SESSION_SECRET` in frontend variables.

## Production setup
Apply `server/schema.sql` to PostgreSQL and configure all variables in `.env.example`. Promote an administrator through a trusted database operator using `UPDATE users SET role='admin' WHERE email='...';` after registration. Public registration cannot assign administrator privileges. Configure the Razorpay webhook URL as `/api/v1/payments/webhook` and set the matching webhook secret. Use HTTPS, a managed PostgreSQL service, backups, and a transactional email provider before public launch.

Verification is a manual admin decision. Public directory profiles are opt-in, and only approved members who have opted in are listed.

## iOS app
The native SwiftUI app and IPA export instructions are in [`ios/README.md`](ios/README.md). Configure a real HTTPS API origin and Apple Developer Team ID, accept the Xcode license on the build Mac, then run `./ios/build-ipa.sh`.

## API deployment
The production container and host checklist are in [`deployment/README.md`](deployment/README.md). Deploying requires a hosting account, managed PostgreSQL, and server-side Razorpay credentials.
