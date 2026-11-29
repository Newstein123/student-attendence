/// Base URL of the AttendEase REST API (must end with /api, no trailing slash).
///
/// - Production (recommended): your Vercel deployment, e.g.
///     https://attendease-api.vercel.app/api
/// - Local backend + Android emulator:  http://10.0.2.2:3000/api
///   (10.0.2.2 is how the emulator reaches your computer's localhost)
/// - Local backend + iOS simulator / Flutter web / desktop:
///     http://localhost:3000/api
const String baseUrl = 'https://student-attendence-eta.vercel.app/api';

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
