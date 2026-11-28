# AttendEase – Student Attendance Management System

CSC452 final project. A teacher logs in, manages students, marks each student **Present / Absent / Late**, reviews attendance history and sees dashboard statistics.

```
Flutter app (Material 3, http)  ──REST/JSON──▶  Express.js API on Vercel  ──mysql2 (TLS)──▶  TiDB Cloud (MySQL)
                                                                                               ▲
                                                                                         DBeaver (manage DB)
```

| Folder | What it is |
|---|---|
| [attendease_api/](attendease_api/) | Node.js + Express REST API (express, mysql2, dotenv, cors). Deployed to Vercel. |
| [attendease_app/](attendease_app/) | Flutter mobile app that calls the API with the `http` package. |
| [docs/API_SPEC.md](docs/API_SPEC.md) | Database schema + every endpoint, request/response and status code. |

## Quick start

1. **Database** – In DBeaver, connect to TiDB Cloud, create a database, run `attendease_api/database/schema.sql` then `seed.sql`.
2. **API** – `cd attendease_api`, copy `.env.example` → `.env`, paste your TiDB *Node.js (mysql2)* connection string into `DATABASE_URL`, set `TOKEN_SECRET`, then `npm install` and `npm run dev`. Test with Thunder Client (import `thunder-collection.json`).
3. **Deploy** – Push to GitHub (check `.env` is **not** in the commit), import the repo in Vercel, set **Root Directory = `attendease_api`**, add env vars `DATABASE_URL` and `TOKEN_SECRET`, deploy.
4. **App** – `cd attendease_app`, `flutter create . --project-name attendease_app`, `flutter pub get`, set `baseUrl` in `lib/api_config.dart` to your Vercel URL + `/api`, `flutter run`.

Demo login (from seed data): `teacher@attendease.com` / `password123`

## Security notes
- Database credentials live only in `.env` (git-ignored) and Vercel environment variables.
- All SQL uses `?` placeholders (parameterized queries).
- Passwords are hashed with scrypt (Node built-in `crypto`); API routes are protected with a signed token.
