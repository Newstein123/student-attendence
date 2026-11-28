import 'dart:async';
import 'dart:convert';

// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'login_screen.dart';

/// Thrown when the server answers with an error (non-2xx) or cannot be reached.
/// statusCode 0 means "no response" (offline / timeout).
class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// Small helpers around the `http` package.
/// Every method returns the decoded JSON (a Map or a List).
class ApiService {
  static const Duration _timeout = Duration(seconds: 15);

  /// Builds e.g. https://.../api/students?search=min
  /// Query values that are null or empty are skipped.
  static Uri _buildUri(String path, Map<String, String?>? query) {
    final uri = Uri.parse('$baseUrl$path');
    if (query == null) return uri;

    final Map<String, String> cleaned = {};
    query.forEach((key, value) {
      if (value != null && value.trim().isNotEmpty) {
        cleaned[key] = value.trim();
      }
    });
    if (cleaned.isEmpty) return uri;
    return uri.replace(queryParameters: cleaned);
  }

  static Future<dynamic> get(String path, {Map<String, String?>? query}) {
    return _send(() => http.get(_buildUri(path, query),
        headers: ApiConfig.headers()));
  }

  static Future<dynamic> post(String path, Map<String, dynamic> body) {
    return _send(() => http.post(_buildUri(path, null),
        headers: ApiConfig.headers(), body: jsonEncode(body)));
  }

  static Future<dynamic> put(String path, Map<String, dynamic> body) {
    return _send(() => http.put(_buildUri(path, null),
        headers: ApiConfig.headers(), body: jsonEncode(body)));
  }

  static Future<dynamic> delete(String path) {
    return _send(() => http.delete(_buildUri(path, null),
        headers: ApiConfig.headers()));
  }

  /// Runs the request, applies a timeout, decodes JSON and converts
  /// error responses into an [ApiException].
  static Future<dynamic> _send(Future<http.Response> Function() request) async {
    http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on TimeoutException {
      throw ApiException(0, 'Server took too long to respond. Try again.');
    } catch (e) {
      // No internet, wrong baseUrl, server down, CORS (web) ...
      throw ApiException(0, 'Cannot reach server. Check your connection.');
    }

    dynamic data;
    if (response.body.isNotEmpty) {
      try {
        data = jsonDecode(response.body);
      } on FormatException {
        data = null; // not JSON (e.g. an HTML error page)
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }

    String message = 'Request failed (${response.statusCode})';
    if (data is Map && data['message'] != null) {
      message = data['message'].toString();
    }
    throw ApiException(response.statusCode, message);
  }
}

/// Turns any error into text that can be shown to the user.
String errorMessage(Object error) {
  if (error is ApiException) return error.message;
  return 'Something went wrong: $error';
}

/// True when the error means "token missing / expired".
bool isUnauthorized(Object error) {
  return error is ApiException &&
      error.statusCode == 401 &&
      ApiConfig.token != null;
}

/// Shows the error in a SnackBar. If the session expired (401) it clears
/// the token and sends the teacher back to the login screen.
void handleApiError(BuildContext context, Object error) {
  if (!context.mounted) return;

  if (isUnauthorized(error)) {
    ApiConfig.logout();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Session expired. Please log in again.')),
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
    return;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(errorMessage(error))),
  );
}

/// Convenience for success messages.
void showMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
