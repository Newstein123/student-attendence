import 'dart:async';

// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'student_detail_screen.dart';
import 'student_form_screen.dart';
import 'widgets.dart';

/// Tab 2: list / search / filter students (CRUD).
/// Uses GET /students, GET /students/classes, DELETE /students/:id.
class StudentsScreen extends StatefulWidget {
  final int refreshSignal;

  const StudentsScreen({super.key, this.refreshSignal = 0});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<dynamic> _students = [];
  List<String> _classes = [];
  String? _selectedClass; // null = all classes
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadClasses();
    _loadStudents();
  }

  @override
  void didUpdateWidget(covariant StudentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadClasses();
      _loadStudents();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // GET /students/classes -> ["CSC452-A", "CSC452-B"]
  Future<void> _loadClasses() async {
    try {
      final data = await ApiService.get('/students/classes');
      if (!mounted) return;
      setState(() {
        _classes = List<dynamic>.from(data as List)
            .map((c) => c.toString())
            .toList();
        // The selected class may have been deleted.
        if (_selectedClass != null && !_classes.contains(_selectedClass)) {
          _selectedClass = null;
        }
      });
    } catch (e) {
      // The student list shows its own error, so stay quiet here.
    }
  }

  // Only the newest request may update the screen (an older, slower
  // response must not overwrite newer filters).
  int _requestId = 0;

  // GET /students?search=&class_name=
  Future<void> _loadStudents() async {
    final int requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await ApiService.get('/students', query: {
        'search': _searchController.text,
        'class_name': _selectedClass,
      });
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _students = data as List;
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

  /// Wait 400ms after the last key press before searching.
  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _loadStudents);
    setState(() {}); // update the clear (x) button
  }

  void _selectClass(String? className) {
    setState(() => _selectedClass = className);
    _loadStudents();
  }

  Future<void> _openCreate() async {
    final bool? saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const StudentFormScreen()),
    );
    if (saved == true && mounted) {
      _loadClasses();
      _loadStudents();
    }
  }

  Future<void> _openEdit(Map<String, dynamic> student) async {
    final bool? saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (context) => StudentFormScreen(student: student)),
    );
    if (saved == true && mounted) {
      _loadClasses();
      _loadStudents();
    }
  }

  Future<void> _openDetail(Map<String, dynamic> student) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            StudentDetailScreen(studentId: toInt(student['id'])),
      ),
    );
    // The student may have been edited on the detail screen.
    if (mounted) {
      _loadClasses();
      _loadStudents();
    }
  }

  // DELETE /students/:id
  Future<void> _deleteStudent(Map<String, dynamic> student) async {
    final bool confirmed = await confirmDialog(
      context,
      title: 'Delete student?',
      message: 'Delete ${student['full_name']} (${student['student_no']})?\n'
          'All of their attendance records will also be deleted.',
      confirmText: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await ApiService.delete('/students/${student['id']}');
      if (!mounted) return;
      showMessage(context, '${student['full_name']} deleted');
      _loadClasses();
      _loadStudents();
    } catch (e) {
      if (!mounted) return;
      handleApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // ----- Search -----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name or student no.',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),

          // ----- Class filter chips -----
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All classes'),
                  selected: _selectedClass == null,
                  onSelected: (_) => _selectClass(null),
                ),
                for (final String className in _classes)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(className),
                      selected: _selectedClass == className,
                      onSelected: (_) => _selectClass(className),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_isLoading && _students.isNotEmpty)
            const LinearProgressIndicator(),
          Expanded(child: _buildList()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_student_fab',
        onPressed: _openCreate,
        icon: const Icon(Icons.person_add),
        label: const Text('Add Student'),
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading && _students.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _loadStudents,
        child: ScrollableMessage(
          child: ErrorState(message: _error!, onRetry: _loadStudents),
        ),
      );
    }

    if (_students.isEmpty) {
      final bool filtered =
          _searchController.text.isNotEmpty || _selectedClass != null;
      return RefreshIndicator(
        onRefresh: _loadStudents,
        child: ScrollableMessage(
          child: EmptyState(
            icon: filtered ? Icons.search_off : Icons.group_outlined,
            message: filtered ? 'No matching students' : 'No students yet',
            subtitle: filtered
                ? 'Try another name, number or class.'
                : 'Tap "Add Student" to create the first one.',
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadStudents,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 88), // room for FAB
        itemCount: _students.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${_students.length} student(s)',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
          final Map<String, dynamic> student =
              Map<String, dynamic>.from(_students[index - 1] as Map);
          return _buildStudentCard(student);
        },
      ),
    );
  }

  Widget _buildStudentCard(Map<String, dynamic> student) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String name = student['full_name']?.toString() ?? '';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: () => _openDetail(student),
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          child: Text(initials(name)),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${student['student_no']}  •  ${student['class_name']}'),
        trailing: PopupMenuButton<String>(
          onSelected: (value) {
            if (value == 'edit') _openEdit(student);
            if (value == 'delete') _deleteStudent(student);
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
      ),
    );
  }
}
