import 'package:flutter/material.dart';

class CreateAssignmentScreen extends StatefulWidget {
  const CreateAssignmentScreen({super.key});

  @override
  State<CreateAssignmentScreen> createState() => _CreateAssignmentScreenState();
}

class _CreateAssignmentScreenState extends State<CreateAssignmentScreen> {
  final _titleCtrl = TextEditingController();
  final _instructionsCtrl = TextEditingController();
  final _pointsCtrl = TextEditingController(text: '100');

  String _assignTo = 'whole-class';
  String _selectedClass = '';
  List<String> _selectedStudents = [];
  List<String> _attachments = [];
  DateTime? _dueDate;
  bool _showClassDropdown = false;
  bool _showStudentDropdown = false;

  final _classes = [
    {'id': 'grade-1', 'name': 'Grade 1'},
    {'id': 'grade-2', 'name': 'Grade 2'},
    {'id': 'grade-3', 'name': 'Grade 3'},
    {'id': 'grade-4', 'name': 'Grade 4'},
    {'id': 'grade-5', 'name': 'Grade 5'},
  ];

  final _studentsByClass = {
    'grade-1': [
      {'id': 's1', 'name': 'Emma Johnson'}, {'id': 's2', 'name': 'Liam Smith'},
      {'id': 's3', 'name': 'Olivia Brown'}, {'id': 's4', 'name': 'Noah Davis'},
      {'id': 's5', 'name': 'Ava Wilson'},
    ],
    'grade-2': [
      {'id': 's6', 'name': 'Sophia Martinez'}, {'id': 's7', 'name': 'Jackson Garcia'},
      {'id': 's8', 'name': 'Isabella Rodriguez'}, {'id': 's9', 'name': 'Lucas Anderson'},
      {'id': 's10', 'name': 'Mia Taylor'},
    ],
    'grade-3': [
      {'id': 's11', 'name': 'Ethan Thomas'}, {'id': 's12', 'name': 'Charlotte Moore'},
      {'id': 's13', 'name': 'Mason Jackson'}, {'id': 's14', 'name': 'Amelia White'},
      {'id': 's15', 'name': 'Oliver Harris'},
    ],
    'grade-4': [
      {'id': 's16', 'name': 'Harper Martin'}, {'id': 's17', 'name': 'Benjamin Thompson'},
      {'id': 's18', 'name': 'Evelyn Lee'}, {'id': 's19', 'name': 'James Walker'},
      {'id': 's20', 'name': 'Abigail Hall'},
    ],
    'grade-5': [
      {'id': 's21', 'name': 'Alexander Allen'}, {'id': 's22', 'name': 'Emily Young'},
      {'id': 's23', 'name': 'Michael King'}, {'id': 's24', 'name': 'Elizabeth Wright'},
      {'id': 's25', 'name': 'Daniel Lopez'},
    ],
  };

  @override
  void dispose() {
    _titleCtrl.dispose();
    _instructionsCtrl.dispose();
    _pointsCtrl.dispose();
    super.dispose();
  }

  String _getStudentName(String id) {
    for (final students in _studentsByClass.values) {
      final match = students.firstWhere((s) => s['id'] == id, orElse: () => {});
      if (match.isNotEmpty) return match['name']!;
    }
    return '';
  }

  void _handleAssignToChange(String value) {
    setState(() {
      _assignTo = value;
      _selectedClass = '';
      _selectedStudents = [];
      _showClassDropdown = false;
      _showStudentDropdown = false;
    });
  }

  void _handleSubmit() {
    if (_titleCtrl.text.trim().isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Assignment created successfully!')),
    );
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _titleCtrl.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(canSubmit),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() {
                  _showClassDropdown = false;
                  _showStudentDropdown = false;
                }),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                  child: Column(
                    children: [
                      _buildTitleCard(),
                      const SizedBox(height: 16),
                      _buildMaterialsCard(),
                      const SizedBox(height: 16),
                      _buildAssigneesCard(),
                      const SizedBox(height: 16),
                      _buildSchedulingCard(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────
  Widget _buildHeader(bool canSubmit) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              ),
              child: const Icon(Icons.arrow_back, size: 20, color: Color(0xFF6B7280)),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Create Assignment',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
          ),
          GestureDetector(
            onTap: canSubmit ? _handleSubmit : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: canSubmit ? const Color(0xFF6366F1) : const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Assign',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: canSubmit ? Colors.white : const Color(0xFF9CA3AF))),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Title & Instructions ─────────────────────────────────
  Widget _buildTitleCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Assignment Title *'),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            onChanged: (_) => setState(() {}),
            decoration: _inputDecoration('e.g., Phonics Practice Module'),
          ),
          const SizedBox(height: 16),
          _label('Instructions (Optional)'),
          const SizedBox(height: 8),
          TextField(
            controller: _instructionsCtrl,
            maxLines: 4,
            decoration: _inputDecoration('Add any special instructions for students...'),
          ),
        ],
      ),
    );
  }

  // ─── Materials ────────────────────────────────────────────
  Widget _buildMaterialsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Add Materials',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _materialBtn('📄', 'Upload File', 'PDF, DOC, etc.',
                  const Color(0xFFE0E7FF), const Color(0xFF6366F1), Icons.attach_file,
                      () => setState(() => _attachments.add('file')))),
              const SizedBox(width: 10),
              Expanded(child: _materialBtn('🔗', 'Add Link', 'External resource',
                  const Color(0xFFDBEAFE), const Color(0xFF3B82F6), Icons.link,
                      () => setState(() => _attachments.add('link')))),
              const SizedBox(width: 10),
              Expanded(child: _materialBtn('🧩', 'Dyssist Game', 'From library',
                  const Color(0xFFE9D5FF), const Color(0xFF8B5CF6), Icons.sports_esports,
                      () => setState(() => _attachments.add('game')))),
            ],
          ),
          if (_attachments.isNotEmpty) ...[
            const SizedBox(height: 12),
            ..._attachments.asMap().entries.map((e) {
              final type = e.value;
              final idx = e.key;
              final emoji = type == 'file' ? '📄' : type == 'link' ? '🔗' : '🧩';
              final label = type == 'file' ? 'Uploaded File' : type == 'link' ? 'External Link' : 'Phonics Adventure';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
                ),
                child: Row(
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(label,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
                    GestureDetector(
                      onTap: () => setState(() => _attachments.removeAt(idx)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('Remove',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFDC2626))),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _materialBtn(String emoji, String title, String subtitle, Color iconBg, Color iconColor,
      IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD1D5DB), width: 2),
        ),
        child: Column(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 8),
            Text('$emoji $title',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: Color(0xFF6B7280))),
          ],
        ),
      ),
    );
  }

  // ─── Assignees ────────────────────────────────────────────
  Widget _buildAssigneesCard() {
    final options = [
      {'value': 'whole-class', 'label': '👥 Whole Class', 'sub': '32 students'},
      {'value': 'group-a', 'label': '📘 Group A', 'sub': '12 students'},
      {'value': 'individual', 'label': '👤 Select Individual Students', 'sub': 'Choose specific'},
    ];

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Assign To'),
          const SizedBox(height: 12),
          ...options.map((opt) {
            final isSelected = _assignTo == opt['value'];
            return GestureDetector(
              onTap: () => _handleAssignToChange(opt['value']!),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFE0E7FF) : const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: isSelected ? const Color(0xFF6366F1) : const Color(0xFFE5E7EB), width: 2),
                ),
                child: Row(
                  children: [
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(opt['label']!,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                        Text(opt['sub']!,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                      ],
                    )),
                    if (isSelected)
                      Container(
                        width: 24, height: 24,
                        decoration: const BoxDecoration(color: Color(0xFF6366F1), shape: BoxShape.circle),
                        child: const Icon(Icons.check, color: Colors.white, size: 14),
                      ),
                  ],
                ),
              ),
            );
          }),

          // Class dropdown for whole-class or individual
          if (_assignTo == 'whole-class' || _assignTo == 'individual') ...[
            const SizedBox(height: 12),
            _label('Select Class'),
            const SizedBox(height: 8),
            _dropdown(
              value: _selectedClass.isEmpty ? 'Select a class'
                  : _classes.firstWhere((c) => c['id'] == _selectedClass)['name']!,
              isOpen: _showClassDropdown,
              onTap: () => setState(() {
                _showClassDropdown = !_showClassDropdown;
                _showStudentDropdown = false;
              }),
              items: _classes.map((c) => c['name']!).toList(),
              onSelect: (name) {
                final cls = _classes.firstWhere((c) => c['name'] == name);
                setState(() {
                  _selectedClass = cls['id']!;
                  _showClassDropdown = false;
                  if (_assignTo == 'individual') _showStudentDropdown = true;
                });
              },
            ),
          ],

          // Student dropdown for individual
          if (_assignTo == 'individual' && _selectedClass.isNotEmpty) ...[
            const SizedBox(height: 12),
            _label('Select Students'),
            const SizedBox(height: 8),
            _dropdown(
              value: _selectedStudents.isEmpty ? 'Select students'
                  : '${_selectedStudents.length} students selected',
              isOpen: _showStudentDropdown,
              onTap: () => setState(() => _showStudentDropdown = !_showStudentDropdown),
              items: (_studentsByClass[_selectedClass] ?? []).map((s) => s['name']!).toList(),
              onSelect: (_) {},
              isCheckbox: true,
              students: _studentsByClass[_selectedClass] ?? [],
              selectedIds: _selectedStudents,
              onToggle: (id) => setState(() {
                if (_selectedStudents.contains(id)) {
                  _selectedStudents.remove(id);
                } else {
                  _selectedStudents.add(id);
                }
              }),
            ),
          ],

          // Selected students list
          if (_assignTo == 'individual' && _selectedStudents.isNotEmpty) ...[
            const SizedBox(height: 12),
            _label('Selected Students'),
            const SizedBox(height: 8),
            ..._selectedStudents.map((id) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              ),
              child: Row(
                children: [
                  const Text('👤', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_getStudentName(id),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
                  GestureDetector(
                    onTap: () => setState(() => _selectedStudents.remove(id)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(8)),
                      child: const Text('Remove',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFDC2626))),
                    ),
                  ),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }

  // ─── Scheduling ───────────────────────────────────────────
  Widget _buildSchedulingCard() {
    return _card(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('📅 Due Date'),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
                    ),
                    child: Text(
                      _dueDate == null ? 'Pick a date'
                          : '${_dueDate!.day}/${_dueDate!.month}/${_dueDate!.year}',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: _dueDate == null ? const Color(0xFF9CA3AF) : const Color(0xFF333333)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('🏆 Points'),
                const SizedBox(height: 8),
                TextField(
                  controller: _pointsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDecoration('100'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Dropdown ─────────────────────────────────────────────
  Widget _dropdown({
    required String value,
    required bool isOpen,
    required VoidCallback onTap,
    required List<String> items,
    required void Function(String) onSelect,
    bool isCheckbox = false,
    List<Map<String, String>> students = const [],
    List<String> selectedIds = const [],
    void Function(String)? onToggle,
  }) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
            ),
            child: Row(
              children: [
                Expanded(child: Text(value,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
                const Icon(Icons.keyboard_arrow_down, color: Color(0xFF6B7280), size: 20),
              ],
            ),
          ),
        ),
        if (isOpen)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8)],
            ),
            constraints: const BoxConstraints(maxHeight: 180),
            child: SingleChildScrollView(
              child: Column(
                children: isCheckbox
                    ? students.map((s) => InkWell(
                  onTap: () => onToggle?.call(s['id']!),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Checkbox(
                          value: selectedIds.contains(s['id']),
                          onChanged: (_) => onToggle?.call(s['id']!),
                          activeColor: const Color(0xFF6366F1),
                        ),
                        const SizedBox(width: 8),
                        Text(s['name']!,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                      ],
                    ),
                  ),
                )).toList()
                    : items.map((item) => InkWell(
                  onTap: () => onSelect(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Text(item,
                            style: const TextStyle(fontSize: 14, color: Color(0xFF333333))),
                      ],
                    ),
                  ),
                )).toList(),
              ),
            ),
          ),
      ],
    );
  }

  // ─── Helpers ──────────────────────────────────────────────
  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: child,
    );
  }

  Widget _label(String text) {
    return Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)));
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB), width: 2)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB), width: 2)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF6366F1), width: 2)),
    );
  }
}