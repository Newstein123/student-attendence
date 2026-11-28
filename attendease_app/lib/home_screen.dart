// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_config.dart';
import 'attendance_history_screen.dart';
import 'dashboard_screen.dart';
import 'login_screen.dart';
import 'mark_attendance_screen.dart';
import 'students_screen.dart';
import 'widgets.dart';

/// Main screen after login: a bottom NavigationBar with 4 tabs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  // Each tab gets a counter. When a tab is selected we increase its counter,
  // and the tab reloads its data in didUpdateWidget (see each tab file).
  final List<int> _refreshSignals = [0, 0, 0, 0];

  static const List<String> _titles = [
    'Dashboard',
    'Students',
    'Mark Attendance',
    'Attendance History',
  ];

  void _onTabSelected(int index) {
    setState(() {
      _refreshSignals[index]++;
      _currentIndex = index;
    });
  }

  Future<void> _logout() async {
    final bool confirmed = await confirmDialog(
      context,
      title: 'Log out?',
      message: 'You will need to log in again to use AttendEase.',
      confirmText: 'Log out',
    );
    if (!confirmed || !mounted) return;

    ApiConfig.logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final String teacherName =
        ApiConfig.teacher?['name']?.toString() ?? 'Teacher';

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_currentIndex]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Tooltip(
              message: teacherName,
              child: CircleAvatar(
                radius: 16,
                child: Text(
                  initials(teacherName),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      // IndexedStack keeps every tab alive, so unsaved attendance
      // or search text is not lost when switching tabs.
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(refreshSignal: _refreshSignals[0]),
          StudentsScreen(refreshSignal: _refreshSignals[1]),
          MarkAttendanceScreen(refreshSignal: _refreshSignals[2]),
          AttendanceHistoryScreen(refreshSignal: _refreshSignals[3]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Students',
          ),
          NavigationDestination(
            icon: Icon(Icons.how_to_reg_outlined),
            selectedIcon: Icon(Icons.how_to_reg),
            label: 'Attendance',
          ),
          NavigationDestination(
            icon: Icon(Icons.history),
            selectedIcon: Icon(Icons.history_toggle_off),
            label: 'History',
          ),
        ],
      ),
    );
  }
}
