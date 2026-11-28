// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'status_style.dart';
import 'widgets.dart';

/// Tab 4: browse, edit and delete saved attendance records.
/// Uses GET /attendance, PUT /attendance/:id, DELETE /attendance/:id,
/// GET /students/classes.
class AttendanceHistoryScreen extends StatefulWidget {
  final int refreshSignal;

  const AttendanceHistoryScreen({super.key, this.refreshSignal = 0});

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  // Default filter: the last 7 days (including today).
  DateTimeRange _range = DateTimeRange(
    start: today().subtract(const Duration(days: 6)),
    end: today(),
  );
  String? _status; // null = all statuses
  String? _selectedClass; // null = all classes
  List<String> _classes = [];

  List<dynamic> _records = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadClasses();
    _loadRecords();
  }

  @override
  void didUpdateWidget(covariant AttendanceHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadClasses();
      _loadRecords();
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
      // The record list shows its own error.
    }
  }

  // Only the newest request may update the screen (an older, slower
  // response must not overwrite newer filters).
  int _requestId = 0;

  // GET /attendance?from=&to=&status=&class_name=
  Future<void> _loadRecords() async {
    final int requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await ApiService.get('/attendance', query: {
        'from': formatDate(_range.start),
        'to': formatDate(_range.end),
        'status': _status,
        'class_name': _selectedClass,
      });
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _records = data as List;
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
      helpText: 'Show attendance between',
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    _loadRecords();
  }

  void _setStatusFilter(String? status) {
    setState(() => _status = status);
    _loadRecords();
  }

  void _setClassFilter(String? className) {
    setState(() => _selectedClass = className);
    _loadRecords();
  }

  Future<void> _editRecord(Map<String, dynamic> record) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _EditAttendanceSheet(record: record),
    );
    if (saved == true && mounted) {
      showMessage(context, 'Attendance updated');
      _loadRecords();
    }
  }

  // DELETE /attendance/:id
  Future<void> _deleteRecord(Map<String, dynamic> record) async {
    final bool confirmed = await confirmDialog(
      context,
      title: 'Delete record?',
      message: 'Delete the attendance of ${record['full_name']} on '
          '${displayDate(record['attendance_date']?.toString() ?? '')}?',
      confirmText: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await ApiService.delete('/attendance/${record['id']}');
      if (!mounted) return;
      showMessage(context, 'Record deleted');
      _loadRecords();
    } catch (e) {
      if (!mounted) return;
      handleApiError(context, e);
    }
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildFilters(),
        if (_isLoading && _records.isNotEmpty) const LinearProgressIndicator(),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    '${shortDate(formatDate(_range.start))} - '
                    '${shortDate(formatDate(_range.end))}',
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
                  onChanged: (String? value) => _setClassFilter(value),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All classes'),
                    ),
                    for (final String className in _classes)
                      DropdownMenuItem<String?>(
                        value: className,
                        child:
                            Text(className, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _status == null,
                  onSelected: (_) => _setStatusFilter(null),
                ),
                for (final String s in attendanceStatuses)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FilterChip(
                      avatar: Icon(StatusStyle.of(s).icon,
                          size: 18, color: StatusStyle.of(s).color),
                      label: Text(StatusStyle.of(s).label),
                      selected: _status == s,
                      showCheckmark: false,
                      onSelected: (_) => _setStatusFilter(s),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading && _records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _loadRecords,
        child: ScrollableMessage(
          child: ErrorState(message: _error!, onRetry: _loadRecords),
        ),
      );
    }
    if (_records.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadRecords,
        child: const ScrollableMessage(
          child: EmptyState(
            icon: Icons.event_note_outlined,
            message: 'No attendance records',
            subtitle: 'Try a different date range or filter.',
          ),
        ),
      );
    }

    // Build a flat list: a header each time the date changes,
    // then the records of that date (API already sorts by date DESC).
    final List<Widget> items = [];
    String? currentDate;
    for (final dynamic r in _records) {
      final Map<String, dynamic> record = Map<String, dynamic>.from(r as Map);
      final String date = record['attendance_date']?.toString() ?? '';
      if (date != currentDate) {
        currentDate = date;
        final int count =
            _records.where((x) => x['attendance_date']?.toString() == date).length;
        items.add(_buildDateHeader(date, count));
      }
      items.add(_buildRecordCard(record));
    }

    return RefreshIndicator(
      onRefresh: _loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: items,
      ),
    );
  }

  Widget _buildDateHeader(String date, int count) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Row(
        children: [
          Icon(Icons.event, size: 18, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${weekdayName(parseDate(date))}, ${displayDate(date)}',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
          Text(
            '$count record(s)',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(Map<String, dynamic> record) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String name = record['full_name']?.toString() ?? '';
    final String? remarks = record['remarks']?.toString();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: () => _editRecord(record),
        leading: CircleAvatar(
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
          child: Text(initials(name)),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${record['student_no']}  •  ${record['class_name']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (remarks != null && remarks.isNotEmpty)
              Text(
                remarks,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(status: record['status']?.toString()),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') _editRecord(record);
                if (value == 'delete') _deleteRecord(record);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet to change one record's status and remarks.
/// PUT /attendance/:id { status, remarks }. Pops `true` when saved.
class _EditAttendanceSheet extends StatefulWidget {
  final Map<String, dynamic> record;

  const _EditAttendanceSheet({required this.record});

  @override
  State<_EditAttendanceSheet> createState() => _EditAttendanceSheetState();
}

class _EditAttendanceSheetState extends State<_EditAttendanceSheet> {
  late String _status;
  late final TextEditingController _remarksController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final String current = widget.record['status']?.toString() ?? 'present';
    _status = attendanceStatuses.contains(current) ? current : 'present';
    _remarksController = TextEditingController(
      text: widget.record['remarks']?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final String remarks = _remarksController.text.trim();
    try {
      await ApiService.put('/attendance/${widget.record['id']}', {
        'status': _status,
        'remarks': remarks.isEmpty ? null : remarks,
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      handleApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String date = widget.record['attendance_date']?.toString() ?? '';

    return Padding(
      // Move the sheet above the keyboard.
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Edit attendance',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.record['full_name']}  •  ${displayDate(date)}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              showSelectedIcon: false,
              selected: <String>{_status},
              onSelectionChanged: _isSaving
                  ? null
                  : (Set<String> selection) =>
                      setState(() => _status = selection.first),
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
            const SizedBox(height: 16),
            TextField(
              controller: _remarksController,
              maxLength: 255,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'Remarks (optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
                label: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
