// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'status_style.dart';
import 'widgets.dart';

/// Tab 3 (key feature): mark Present / Absent / Late for a whole class.
/// Uses GET /students/classes, GET /attendance/sheet, POST /attendance/bulk.
class MarkAttendanceScreen extends StatefulWidget {
  final int refreshSignal;

  const MarkAttendanceScreen({super.key, this.refreshSignal = 0});

  @override
  State<MarkAttendanceScreen> createState() => _MarkAttendanceScreenState();
}

class _MarkAttendanceScreenState extends State<MarkAttendanceScreen> {
  DateTime _selectedDate = today();
  String? _selectedClass; // null = all classes
  List<String> _classes = [];

  List<dynamic> _rows = []; // one row per student from /attendance/sheet
  final Map<int, String> _statuses = {}; // student_id -> status
  final Map<int, String> _remarks = {}; // student_id -> remarks

  bool _isLoading = true;
  bool _isSaving = false;
  bool _dirty = false; // true when there are unsaved changes
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadClasses();
    _loadSheet();
  }

  @override
  void didUpdateWidget(covariant MarkAttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Refresh when the tab is selected again, but never throw away
    // attendance the teacher has not saved yet.
    if (oldWidget.refreshSignal != widget.refreshSignal && !_dirty) {
      _loadClasses();
      _loadSheet();
    }
  }

  Future<void> _loadClasses() async {
    try {
      final data = await ApiService.get('/students/classes');
      if (!mounted) return;
      setState(() {
        _classes = (data as List).map((c) => c.toString()).toList();
        if (_selectedClass != null && !_classes.contains(_selectedClass)) {
          _selectedClass = null;
        }
      });
    } catch (e) {
      // The sheet shows its own error.
    }
  }

  // Only the newest request may update the screen (an older, slower
  // response must not overwrite newer filters).
  int _requestId = 0;

  // GET /attendance/sheet?date=YYYY-MM-DD&class_name=
  Future<void> _loadSheet() async {
    final int requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await ApiService.get('/attendance/sheet', query: {
        'date': formatDate(_selectedDate),
        'class_name': _selectedClass,
      });
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _rows = data as List;
        _statuses.clear();
        _remarks.clear();
        // Pre-fill with what is already saved for that date.
        for (final dynamic row in _rows) {
          final int id = toInt(row['student_id']);
          final String? status = row['status']?.toString();
          final String? remarks = row['remarks']?.toString();
          if (status != null && status.isNotEmpty) _statuses[id] = status;
          if (remarks != null && remarks.isNotEmpty) _remarks[id] = remarks;
        }
        _dirty = false;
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

  /// Ask before throwing away unsaved changes. Returns true if OK to continue.
  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return confirmDialog(
      context,
      title: 'Discard changes?',
      message: 'You have unsaved attendance. Discard it and continue?',
      confirmText: 'Discard',
      destructive: true,
    );
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: today(), // no future dates
      helpText: 'Attendance date',
    );
    if (picked == null || !mounted) return;
    if (!await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() => _selectedDate = picked);
    _loadSheet();
  }

  Future<void> _changeClass(String? className) async {
    if (className == _selectedClass) return;
    if (!await _confirmDiscard()) return;
    if (!mounted) return;
    setState(() => _selectedClass = className);
    _loadSheet();
  }

  Future<void> _reload() async {
    if (!await _confirmDiscard()) return;
    if (!mounted) return;
    await _loadSheet();
  }

  void _setStatus(int studentId, String? status) {
    setState(() {
      if (status == null) {
        _statuses.remove(studentId);
      } else {
        _statuses[studentId] = status;
      }
      _dirty = true;
    });
  }

  void _markAllPresent() {
    setState(() {
      for (final dynamic row in _rows) {
        _statuses[toInt(row['student_id'])] = 'present';
      }
      _dirty = true;
    });
  }

  Future<void> _editRemarks(int studentId, String studentName) async {
    final String? text = await showDialog<String>(
      context: context,
      builder: (context) => TextInputDialog(
        title: 'Remarks for $studentName',
        label: 'Remarks (optional)',
        initialValue: _remarks[studentId] ?? '',
      ),
    );
    if (text == null || !mounted) return;
    setState(() {
      if (text.isEmpty) {
        _remarks.remove(studentId);
      } else {
        _remarks[studentId] = text;
      }
      _dirty = true;
    });
  }

  // POST /attendance/bulk { attendance_date, records: [...] }
  Future<void> _save() async {
    final List<Map<String, dynamic>> records = [];
    _statuses.forEach((studentId, status) {
      records.add({
        'student_id': studentId,
        'status': status,
        'remarks': _remarks[studentId],
      });
    });
    if (records.isEmpty) return;

    setState(() => _isSaving = true);
    try {
      final data = await ApiService.post('/attendance/bulk', {
        'attendance_date': formatDate(_selectedDate),
        'records': records,
      });
      if (!mounted) return;
      final int saved =
          data is Map ? toInt(data['saved']) : records.length;
      setState(() {
        _isSaving = false;
        _dirty = false;
      });
      showMessage(context, 'Saved $saved records');
      _loadSheet();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      handleApiError(context, e);
    }
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildFilters(),
        if (!_isLoading && _error == null && _rows.isNotEmpty)
          _buildSummaryBar(),
        if (_isLoading && _rows.isNotEmpty) const LinearProgressIndicator(),
        Expanded(child: _buildList()),
        if (_rows.isNotEmpty && _error == null) _buildSaveBar(),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _isSaving ? null : _pickDate,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(
                formatDate(_selectedDate) == formatDate(today())
                    ? 'Today'
                    : displayDateTime(_selectedDate),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String?>(
              value: _selectedClass,
              isExpanded: true,
              underline: const SizedBox(),
              hint: const Text('All classes'),
              onChanged: _isSaving
                  ? null
                  : (String? value) => _changeClass(value),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All classes'),
                ),
                for (final String className in _classes)
                  DropdownMenuItem<String?>(
                    value: className,
                    child: Text(className, overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryBar() {
    int present = 0;
    int absent = 0;
    int lateCount = 0;
    for (final String status in _statuses.values) {
      if (status == 'present') present++;
      if (status == 'absent') absent++;
      if (status == 'late') lateCount++;
    }
    final int unmarked = _rows.length - present - absent - lateCount;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _counter('P', present, presentColor),
                _counter('A', absent, absentColor),
                _counter('L', lateCount, lateColor),
                _counter('?', unmarked, unmarkedColor),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _isSaving ? null : _markAllPresent,
            icon: const Icon(Icons.done_all),
            label: const Text('All present'),
          ),
        ],
      ),
    );
  }

  Widget _counter(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '$label $count',
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading && _rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _loadSheet,
        child: ScrollableMessage(
          child: ErrorState(message: _error!, onRetry: _loadSheet),
        ),
      );
    }
    if (_rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadSheet,
        child: const ScrollableMessage(
          child: EmptyState(
            icon: Icons.group_off,
            message: 'No students to mark',
            subtitle: 'Add students in the Students tab first.',
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: _rows.length,
        itemBuilder: (context, index) =>
            _buildStudentRow(Map<String, dynamic>.from(_rows[index] as Map)),
      ),
    );
  }

  Widget _buildStudentRow(Map<String, dynamic> row) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final int id = toInt(row['student_id']);
    final String name = row['full_name']?.toString() ?? '';
    final String? status = _statuses[id];
    final String? remarks = _remarks[id];
    final bool alreadySaved = row['attendance_id'] != null;
    final Color accent =
        status == null ? colors.outlineVariant : StatusStyle.of(status).color;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accent, width: 5)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: accent.withAlpha(40),
                  child: Text(
                    initials(name),
                    style: TextStyle(fontSize: 13, color: colors.onSurface),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${row['student_no']}  •  ${row['class_name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12, color: colors.onSurfaceVariant),
                      ),
                      if (remarks != null)
                        Text(
                          'Note: $remarks',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remarks',
                  icon: Icon(remarks == null
                      ? Icons.note_add_outlined
                      : Icons.sticky_note_2),
                  onPressed: _isSaving ? null : () => _editRemarks(id, name),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              // A status that is already saved on the server can be changed
              // but not cleared (bulk save would silently keep the old one).
              // Use the History tab to delete a saved record.
              emptySelectionAllowed: status == null || !alreadySaved,
              showSelectedIcon: false,
              selected: status == null ? <String>{} : <String>{status},
              onSelectionChanged: _isSaving
                  ? null
                  : (Set<String> selection) => _setStatus(
                      id, selection.isEmpty ? null : selection.first),
              segments: [
                for (final String s in attendanceStatuses)
                  ButtonSegment<String>(
                    value: s,
                    // Text only (no icon) so 3 segments fit on small phones.
                    label: Text(
                      StatusStyle.of(s).label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: StatusStyle.of(s).color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveBar() {
    final int count = _statuses.length;
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Material(
      elevation: 3,
      color: colors.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _dirty ? 'Unsaved changes' : 'All changes saved',
                style: TextStyle(
                  color: _dirty ? lateColor : colors.onSurfaceVariant,
                  fontWeight: _dirty ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: (count == 0 || _isSaving) ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text('Save ($count)'),
            ),
          ],
        ),
      ),
    );
  }
}
