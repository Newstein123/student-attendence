// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_service.dart';
import 'widgets.dart';

/// One form for both CREATE and EDIT.
/// student == null  -> POST /students
/// student != null  -> PUT  /students/:id
class StudentFormScreen extends StatefulWidget {
  final Map<String, dynamic>? student;

  const StudentFormScreen({super.key, this.student});

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _studentNoController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _classController = TextEditingController();

  List<String> _classes = [];
  bool _isSaving = false;

  bool get _isEdit => widget.student != null;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? s = widget.student;
    if (s != null) {
      _studentNoController.text = s['student_no']?.toString() ?? '';
      _nameController.text = s['full_name']?.toString() ?? '';
      _emailController.text = s['email']?.toString() ?? '';
      _classController.text = s['class_name']?.toString() ?? '';
    }
    _loadClasses();
  }

  @override
  void dispose() {
    _studentNoController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _classController.dispose();
    super.dispose();
  }

  // Existing classes are shown as quick-pick chips.
  Future<void> _loadClasses() async {
    try {
      final data = await ApiService.get('/students/classes');
      if (!mounted) return;
      setState(() {
        _classes = (data as List).map((c) => c.toString()).toList();
      });
    } catch (e) {
      // Optional helper only; ignore errors.
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final String email = _emailController.text.trim();
    final Map<String, dynamic> body = {
      'student_no': _studentNoController.text.trim(),
      'full_name': _nameController.text.trim(),
      'email': email.isEmpty ? null : email,
      'class_name': _classController.text.trim(),
    };

    setState(() => _isSaving = true);
    try {
      if (_isEdit) {
        await ApiService.put('/students/${widget.student!['id']}', body);
      } else {
        await ApiService.post('/students', body);
      }
      if (!mounted) return;
      showMessage(
        context,
        _isEdit
            ? 'Student updated'
            : '${body['full_name']} added successfully',
      );
      Navigator.pop(context, true); // tell the list to refresh
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      // e.g. 409 "Student number already exists" comes from the server.
      handleApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Student' : 'Add Student'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: MaxWidth(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _studentNoController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    maxLength: 20,
                    decoration: const InputDecoration(
                      labelText: 'Student number *',
                      hintText: 'e.g. CSC2024001',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Student number is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Full name *',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Full name is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      labelText: 'Email (optional)',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isNotEmpty && !text.contains('@')) {
                        return 'Enter a valid email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _classController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    maxLength: 50,
                    decoration: const InputDecoration(
                      labelText: 'Class *',
                      hintText: 'e.g. CSC452-A',
                      prefixIcon: Icon(Icons.class_outlined),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Class is required';
                      }
                      return null;
                    },
                  ),
                  if (_classes.isNotEmpty) ...[
                    Text(
                      'Existing classes',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final String className in _classes)
                          ActionChip(
                            label: Text(className),
                            onPressed: () => setState(
                                () => _classController.text = className),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : Icon(_isEdit ? Icons.save : Icons.person_add),
                      label: Text(_isEdit ? 'Save changes' : 'Add student'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
