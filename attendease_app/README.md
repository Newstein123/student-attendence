# AttendEase – Flutter App

Flutter client for **AttendEase – Student Attendance Management System** (CSC452 final project).
It talks to the Express REST API in `../attendease_api` (contract: `../docs/API_SPEC.md`).

Only two dependencies are used: the Flutter SDK and [`http`](https://pub.dev/packages/http).

## Setup

1. Install Flutter (3.24 or newer): https://docs.flutter.dev/get-started/install
2. Generate the platform folders (android/ios/web/...). This does **not** overwrite `lib/`:
   ```bash
   cd attendease_app
   flutter create . --project-name attendease_app
   flutter pub get
   ```
3. Run. The API URL is chosen at launch with `--dart-define` (no code edits needed).
   `lib/api_config.dart` reads `API_URL` and defaults to the deployed Vercel API.

   | Use case | Command |
   |---|---|
   | Deployed API on Vercel (default, for the demo) | `flutter run -d chrome --web-port 8080` |
   | Local backend (`npm run dev` on port 3000) | `flutter run -d chrome --web-port 8080 --dart-define-from-file=config/local.json` |
   | Local backend from Android emulator | `flutter run --dart-define-from-file=config/android_emulator.json` |

   The URLs live in `config/*.json`. They are not secrets (the app exposes them anyway), so
   they are committed – unlike the backend's `.env`, which holds the database password.
   After switching config, stop the app and run again (hot reload does not re-read defines).

### Android notes
- Release builds need internet permission. Add this inside `<manifest>` in
  `android/app/src/main/AndroidManifest.xml` (debug builds already have it):
  ```xml
  <uses-permission android:name="android.permission.INTERNET"/>
  ```
- Plain `http://` URLs (e.g. `http://10.0.2.2:3000`) are blocked by Android by default.
  For local testing only, add `android:usesCleartextTraffic="true"` to the `<application>` tag.
  Using the Vercel **https** URL avoids this completely.

## Demo login

```
Email:    teacher@attendease.com
Password: password123
```

## Project structure (`lib/`)

| File | Purpose | Endpoints used |
|---|---|---|
| `main.dart` | `MaterialApp`, Material 3 light/dark theme (indigo seed) | – |
| `api_config.dart` | `baseUrl`, in-memory token + teacher, request headers, logout | – |
| `api_service.dart` | `ApiService.get/post/put/delete` (timeout, JSON decode, `ApiException`), `handleApiError` (SnackBar, 401 → login) | – |
| `status_style.dart` | Label / icon / color for present, absent, late | – |
| `widgets.dart` | `StatusChip`, `EmptyState`, `ErrorState`, `StatCard`, dialogs, date helpers | – |
| `login_screen.dart` | Teacher login | `POST /auth/login` |
| `register_screen.dart` | Create teacher account | `POST /auth/register` |
| `home_screen.dart` | `NavigationBar` with 4 tabs + logout | – |
| `dashboard_screen.dart` | Stat cards, attendance rate, hand-drawn 7-day stacked bar chart | `GET /dashboard/stats`, `GET /dashboard/trend` |
| `students_screen.dart` | Search (debounced), class filter chips, list, delete | `GET /students`, `GET /students/classes`, `DELETE /students/:id` |
| `student_form_screen.dart` | One form for add + edit | `POST /students`, `PUT /students/:id`, `GET /students/classes` |
| `student_detail_screen.dart` | Student info, summary, history, date-range filter | `GET /students/:id/attendance` |
| `mark_attendance_screen.dart` | Mark Present/Absent/Late for a class & date, remarks, mark all present, bulk save | `GET /attendance/sheet`, `POST /attendance/bulk`, `GET /students/classes` |
| `attendance_history_screen.dart` | Filter by date range / status / class, grouped by date, edit & delete | `GET /attendance`, `PUT /attendance/:id`, `DELETE /attendance/:id`, `GET /students/classes` |

## How it works (for the presentation)

- **Login** stores the JWT in `ApiConfig.token` (memory only). Every request adds
  `Authorization: Bearer <token>` via `ApiConfig.headers()`.
- **Errors**: the API always returns `{ "message": "..." }`. `ApiService` throws an
  `ApiException(statusCode, message)` and screens show it in a SnackBar with
  `handleApiError`. A `401` clears the token and returns to the login screen.
- **Screens** follow the course pattern: `StatefulWidget` → `initState()` fetches data →
  `setState()` updates the UI → `Navigator.push` opens forms and waits for a result
  (`true` = something changed → reload the list).
- **Mark attendance** keeps a `Map<int, String>` of `student_id → status`. Saving sends only
  the marked students to `POST /attendance/bulk` (the server upserts them).
- **Chart** on the dashboard is built from plain `Row`/`Column`/`Expanded` widgets — each
  bar's height is `total / maxTotal`, split by `flex` into present/late/absent.
