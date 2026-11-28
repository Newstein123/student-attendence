// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The three attendance statuses used by the API (always lowercase).
const List<String> attendanceStatuses = ['present', 'absent', 'late'];

/// Shared colors for each status so every screen looks consistent.
const Color presentColor = Color(0xFF2E7D32); // green
const Color absentColor = Color(0xFFC62828); // red
const Color lateColor = Color(0xFFEF6C00); // amber / orange
const Color unmarkedColor = Color(0xFF757575); // grey

/// Label + icon + color for one attendance status.
class StatusStyle {
  final String label;
  final IconData icon;
  final Color color;

  const StatusStyle(this.label, this.icon, this.color);

  /// Returns the style for 'present', 'absent', 'late' (or "Unmarked" for null).
  static StatusStyle of(String? status) {
    switch (status) {
      case 'present':
        return const StatusStyle('Present', Icons.check_circle, presentColor);
      case 'absent':
        return const StatusStyle('Absent', Icons.cancel, absentColor);
      case 'late':
        return const StatusStyle('Late', Icons.schedule, lateColor);
      default:
        return const StatusStyle(
            'Unmarked', Icons.help_outline, unmarkedColor);
    }
  }
}
