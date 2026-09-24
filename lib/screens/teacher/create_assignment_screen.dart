import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/recommendation_api_service.dart' show activityDisplayName;
import '../../services/teacher_assignment_service.dart';

/// A teacher picks a game and level for one or more children. It becomes
/// that child's Today's Challenge on their home screen until they play it.
///
/// This used to be a mock form (hard-coded students, nothing saved). It now
/// reads real children and writes teacher_assignments.
class CreateAssignmentScreen extends StatefulWidget {
  const CreateAssignmentScreen({super.key});

  @override
  State<CreateAssignmentScreen> createState() => _CreateAssignmentScreenState();
}

class _CreateAssignmentScreenState extends State<CreateAssignmentScreen> {
  static const _accent = Color(0xFF6366F1);

  final _noteCtrl = TextEditingController();

  List<Map<String, dynamic>> _children = [];
  List<TeacherAssignment> _mine = [];
  bool _loading = true;
  bool _saving = false;

  String? _activityCode;
  int _level = 1;
  final Set<String> _selectedChildIds = {};
  DateTime? _dueDate;

  bool get _canSubmit =>
      !_saving && _activityCode != null && _selectedChildIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      TeacherAssignmentService.allChildren(),
      TeacherAssignmentService.mine(),
    ]);
    if (!mounted) return;
    setState(() {
      _children = results[0] as List<Map<String, dynamic>>;
      _mine = results[1] as List<TeacherAssignment>;
      _loading = false;
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _saving = true);
    try {
      await TeacherAssignmentService.create(
        childIds: _selectedChildIds.toList(),
        activityCode: _activityCode!,
        levelNumber: _level,
        note: _noteCtrl.text,
        dueDate: _dueDate,
      );
      if (!mounted) return;
      final n = _selectedChildIds.length;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Assigned ${activityDisplayName(_activityCode!)} to $n ${n == 1 ? 'student' : 'students'}.'),
      ));
      setState(() {
        _selectedChildIds.clear();
        _noteCtrl.clear();
        _dueDate = null;
        _saving = false;
      });
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("Couldn't save the assignment: $e"),
      ));
    }
  }

  Future<void> _delete(TeacherAssignment a) async {
    try {
      await TeacherAssignmentService.delete(a.id);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Couldn't remove it: $e")));
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _gameCard(),
                              const SizedBox(height: 16),
                              _studentsCard(),
                              const SizedBox(height: 16),
                              _extrasCard(),
                              const SizedBox(height: 24),
                              _mineCard(),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              ),
              child: const Icon(Icons.arrow_back,
                  size: 20, color: Color(0xFF6B7280)),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Assign a Challenge',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF333333))),
          ),
          GestureDetector(
            onTap: _canSubmit ? _submit : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: _canSubmit ? _accent : const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_saving ? 'Saving…' : 'Assign',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _canSubmit ? Colors.white : const Color(0xFF9CA3AF))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gameCard() {
    return _card(
      title: '1. Pick a game',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final code in TeacherAssignmentService.assignableActivities)
                ChoiceChip(
                  label: Text(activityDisplayName(code)),
                  selected: _activityCode == code,
                  selectedColor: _accent.withOpacity(0.15),
                  onSelected: (_) => setState(() => _activityCode = code),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _label('Level'),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('Level 1')),
              ButtonSegment(value: 2, label: Text('Level 2')),
              ButtonSegment(value: 3, label: Text('Level 3')),
            ],
            selected: {_level},
            onSelectionChanged: (s) => setState(() => _level = s.first),
          ),
        ],
      ),
    );
  }

  Widget _studentsCard() {
    final allSelected = _children.isNotEmpty &&
        _selectedChildIds.length == _children.length;
    return _card(
      title: '2. Choose students',
      trailing: _children.isEmpty
          ? null
          : TextButton(
              onPressed: () => setState(() {
                if (allSelected) {
                  _selectedChildIds.clear();
                } else {
                  _selectedChildIds
                    ..clear()
                    ..addAll(_children.map((c) => c['id'].toString()));
                }
              }),
              child: Text(allSelected ? 'Clear all' : 'Select all'),
            ),
      child: _children.isEmpty
          ? const Text('No students found.',
              style: TextStyle(color: Color(0xFF6B7280)))
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _children)
                  FilterChip(
                    label: Text(c['name']?.toString() ?? 'Student'),
                    selected: _selectedChildIds.contains(c['id'].toString()),
                    selectedColor: _accent.withOpacity(0.15),
                    onSelected: (on) => setState(() {
                      final id = c['id'].toString();
                      on ? _selectedChildIds.add(id) : _selectedChildIds.remove(id);
                    }),
                  ),
              ],
            ),
    );
  }

  Widget _extrasCard() {
    return _card(
      title: '3. Note and due date (optional)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: _input('A short note the child will see, e.g. "Try the sh sounds!"'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event, size: 18),
            label: Text(_dueDate == null
                ? 'Add a due date'
                : 'Due ${DateFormat('MMM d, yyyy').format(_dueDate!)}'),
          ),
        ],
      ),
    );
  }

  Widget _mineCard() {
    return _card(
      title: 'Your assignments',
      child: _mine.isEmpty
          ? const Text('Nothing assigned yet.',
              style: TextStyle(color: Color(0xFF6B7280)))
          : Column(
              children: [
                for (final a in _mine)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      a.isDone ? Icons.check_circle : Icons.schedule,
                      color: a.isDone
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B),
                    ),
                    title: Text('${a.childName ?? 'Student'} · ${a.activityLabel}'),
                    subtitle: Text([
                      a.isDone ? 'Done' : 'Not played yet',
                      if (a.dueDate != null)
                        'due ${DateFormat('MMM d').format(a.dueDate!)}',
                      if (a.note != null) '"${a.note}"',
                    ].join(' · ')),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFF9CA3AF)),
                      onPressed: () => _delete(a),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _card({required String title, Widget? trailing, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333))),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _label(String text) => Text(text,
      style: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)));

  InputDecoration _input(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
      );
}
