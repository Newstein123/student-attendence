// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'status_style.dart';
import 'student_form_screen.dart';
import 'widgets.dart';

/// Shows one student's info, attendance summary and history.
/// Uses GET /students/:id/attendance?from=&to=
class StudentDetailScreen extends StatefulWidget {
  final int studentId;

  const StudentDetailScreen({super.key, required this.studentId});

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  Map<String, dynamic>? _student;
  Map<String, dynamic> _summary = {};
  List<dynamic> _records = [];
  DateTimeRange? _range; // null = all time
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  // Only the newest request may update the screen (an older, slower
  // response must not overwrite newer filters).
  int _requestId = 0;

  Future<void> _loadData() async {
    final int requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await ApiService.get(
        '/students/${widget.studentId}/attendance',
        query: {
          'from': _range == null ? null : formatDate(_range!.start),
          'to': _range == null ? null : formatDate(_range!.end),
        },
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _student = Map<String, dynamic>.from(data['student'] as Map);
        _summary = Map<String, dynamic>.from(data['summary'] as Map);
        _records = data['records'] as List;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _isLoading = false;
        _error = errorMessage(e);
      });
      if (isUnauthorized(e)) handleApiError(context, e);
    }
  }

  Future<void> _pickRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today(),
      initialDateRange: _range,
      helpText: 'Filter attendance',
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    _loadData();
  }

  void _clearRange() {
    setState(() => _range = null);
    _loadData();
  }

  Future<void> _editStudent() async {
    if (_student == null) return;
    final bool? saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (context) => StudentFormScreen(student: _student)),
    );
    if (saved == true && mounted) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Details'),
        actions: [
          IconButton(
            tooltip: 'Edit student',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _student == null ? null : _editStudent,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _student == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _loadData,
        child: ScrollableMessage(
          child: ErrorState(message: _error!, onRetry: _loadData),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_isLoading) const LinearProgressIndicator(),
          _buildHeader(),
          const SizedBox(height: 12),
          _buildSummary(),
          const SizedBox(height: 16),
          _buildRangeRow(),
          const SizedBox(height: 8),
          if (_records.isEmpty)
            const EmptyState(
              icon: Icons.event_busy,
              message: 'No attendance records',
              subtitle: 'Records appear here after attendance is marked.',
            )
          else
            ..._records.map((r) => _buildRecordTile(
                Map<String, dynamic>.from(r as Map))),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Map<String, dynamic> s = _student!;
    final String name = s['full_name']?.toString() ?? '';
    final String? email = s['email']?.toString();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
              child: Text(initials(name), style: const TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  _infoRow(Icons.badge_outlined, s['student_no']?.toString() ?? ''),
                  _infoRow(Icons.class_outlined, s['class_name']?.toString() ?? ''),
                  _infoRow(Icons.email_outlined,
                      (email == null || email.isEmpty) ? 'No email' : email),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    final Color color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                style: TextStyle(color: color),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final double rate = toDouble(_summary['attendance_rate']);
    final int total = toInt(_summary['total']);
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Attendance rate',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                Text(
                  '${rate.toStringAsFixed(1)}%',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: (rate / 100).clamp(0.0, 1.0).toDouble(),
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _countChip('Present', toInt(_summary['present']), presentColor),
                _countChip('Absent', toInt(_summary['absent']), absentColor),
                _countChip('Late', toInt(_summary['late']), lateColor),
                _countChip('Total', total, colors.primary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _countChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildRangeRow() {
    return Row(
      children: [
        Expanded(
          child: Text(
            _range == null
                ? 'All records'
                : '${displayDateTime(_range!.start)} - ${displayDateTime(_range!.end)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (_range != null)
          IconButton(
            tooltip: 'Clear filter',
            icon: const Icon(Icons.close),
            onPressed: _clearRange,
          ),
        OutlinedButton.icon(
          onPressed: _pickRange,
          icon: const Icon(Icons.date_range, size: 18),
          label: const Text('Filter'),
        ),
      ],
    );
  }

  Widget _buildRecordTile(Map<String, dynamic> record) {
    final String date = record['attendance_date']?.toString() ?? '';
    final String? remarks = record['remarks']?.toString();
    final StatusStyle style = StatusStyle.of(record['status']?.toString());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(style.icon, color: style.color),
        title: Text(displayDate(date)),
        subtitle: Text(
          (remarks == null || remarks.isEmpty)
              ? weekdayName(parseDate(date))
              : '${weekdayName(parseDate(date))}  •  $remarks',
        ),
        trailing: StatusChip(status: record['status']?.toString()),
      ),
    );
  }
}
