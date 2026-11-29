/// Base URL of the AttendEase REST API (must end with /api, no trailing slash).
///
/// It is read at build time from the `API_URL` define, so you can switch
/// between the deployed API and a local backend WITHOUT editing code:
///
///   flutter run -d chrome                                         -> Vercel (default)
///   flutter run -d chrome --dart-define-from-file=config/local.json -> localhost:3000
///   flutter run --dart-define=API_URL=http://10.0.2.2:3000/api     -> Android emulator
///
/// (10.0.2.2 is how the Android emulator reaches your computer's localhost.)
/// This URL is not a secret – anyone using the app can see it – so the
/// config/*.json files are safe to commit, unlike the backend's .env.
const String baseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://student-attendence-eta.vercel.app/api',
);

/// Holds the logged-in session in memory (no shared_preferences),
/// so closing the app logs the teacher out.
class ApiConfig {
  /// JWT token returned by POST /auth/login.
  static String? token;

  /// The logged-in teacher object: { id, name, email, created_at }.
  static Map<String, dynamic>? teacher;

  /// Headers sent with every request.
  static Map<String, String> headers() {
    final Map<String, String> result = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (token != null) {
      result['Authorization'] = 'Bearer $token';
    }
    return result;
  }

  /// Forget the session.
  static void logout() {
    token = null;
    teacher = null;
  }
}
