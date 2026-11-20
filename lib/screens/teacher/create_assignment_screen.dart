import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/recommendation_api_service.dart' show activityDisplayName;
import '../../services/teacher_assignment_service.dart';

import '../../theme/themed_colors.dart';
import '../../services/activity_progress_service.dart';
import '../../services/supabase_client.dart';
/// A teacher picks a game and level for one or more children. It becomes
/// that child's Today's Challenge on their home screen until they play it.
///
/// This used to be a mock form (hard-coded students, nothing saved). It now
/// reads real children and writes teacher_assignments.
class CreateAssignmentScreen extends StatefulWidget {
  /// Children to pre-select, e.g. from a student's "Assign Task" button.// AFTER
  final List<String> initialChildIds;

  /// Group to pre-select (the group currently open on the dashboard).
  final String? initialGroupId;

  /// The group open on the dashboard (null = All Classes). The screen only
  /// offers this group and its students, or everyone when null.
  final String? scopeGroupId;

  const CreateAssignmentScreen({
    super.key,
    this.initialChildIds = const [],
    this.initialGroupId,
    this.scopeGroupId,
  });

  @override
  State<CreateAssignmentScreen> createState() => _CreateAssignmentScreenState();
}

/// Who the assignment goes to: the whole class, one grade, or a hand-picked
/// set of children.
enum _Audience { wholeClass, grade, group, individual }

class _CreateAssignmentScreenState extends State<CreateAssignmentScreen> {
  static const _accent = Color(0xFF6366F1);
  static const _border = Color(0xFFE2E8F0);

  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _pointsCtrl = TextEditingController(text: '100');

  List<Map<String, dynamic>> _children = [];
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  String? _activityCode;
  int _level = 1;
  int _maxUnlockedLevel = 3;
  String? _link;
  ({String url, String name})? _file;
  bool _uploading = false;
  bool _requireSubmission = false;
  // AFTER
  _Audience _audience = _Audience.wholeClass;
  String? _grade;
  List<TeacherGroup> _groups = [];
  String? _groupId;
  final Set<String> _pickedChildIds = {};
  DateTime? _dueDate;

  String _idOf(Map<String, dynamic> c) => c['id'].toString();
  String? _gradeOf(Map<String, dynamic> c) => c['grade']?.toString();

  /// The open group, or null for All Classes (or if it no longer exists).
  TeacherGroup? get _scopeGroup {
    final id = widget.scopeGroupId;
    if (id == null) return null;
    for (final g in _groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// The students this screen may assign to: the open group's members, or
  /// every linked student under All Classes.
  List<Map<String, dynamic>> get _scopeChildren {
    final g = _scopeGroup;
    if (g == null) return _children;
    return _children.where((c) => g.childIds.contains(_idOf(c))).toList();
  }

  /// Distinct grades, lowest first, for the "Assign To" options.
  List<String> get _grades {
    final g = _children.map(_gradeOf).whereType<String>().where((g) => g.isNotEmpty).toSet().toList();
    g.sort((a, b) => (int.tryParse(a) ?? 99).compareTo(int.tryParse(b) ?? 99));
    return g;
  }

  Set<String> get _selectedChildIds {
    switch (_audience) {
      case _Audience.wholeClass:
        return _scopeChildren.map(_idOf).toSet();
      case _Audience.grade:
        return _children.where((c) => _gradeOf(c) == _grade).map(_idOf).toSet();
     // AFTER
      case _Audience.group:
        {
          final inGroup = _groups
              .where((g) => g.id == _groupId)
              .expand((g) => g.childIds)
              .toSet();
          return inGroup.intersection(_children.map(_idOf).toSet());
        }
      case _Audience.individual:
        return _pickedChildIds;
    }
  }

  bool get _canSubmit =>
      !_saving && !_uploading && _hasMaterial && _selectedChildIds.isNotEmpty;

  /// A game, a file, a link or a request to hand in work — any one is
  /// enough to assign.
  bool get _hasMaterial =>
      _activityCode != null || _file != null || _link != null || _requireSubmission;

  /// Why Assign is disabled, shown when the teacher taps it anyway.
  String? get _missingReason {
    if (_uploading) return 'Wait for the file to finish uploading.';
    if (!_hasMaterial) return 'Add a file, a link or a Dyssist Game, or ask students to submit a file.';
    if (_selectedChildIds.isEmpty) return 'Choose who to assign it to.';
    return null;
  }

  @override
  void initState() {
    super.initState();
   // AFTER
    if (widget.initialChildIds.isNotEmpty) {
      _audience = _Audience.individual;
      _pickedChildIds.addAll(widget.initialChildIds);
    } else if (widget.initialGroupId != null || widget.scopeGroupId != null) {
      _audience = _Audience.group;
      _groupId = widget.initialGroupId ?? widget.scopeGroupId;
    }
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    _pointsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // AFTER
      final children = await TeacherAssignmentService.allChildren();
      final groups = await TeacherGroupService.mine();
      if (!mounted) return;
      setState(() {
        _children = children;
        _groups = groups;
        if (_audience == _Audience.group && !groups.any((g) => g.id == _groupId)) {
          _audience = _Audience.wholeClass;
          _groupId = null;
        }
        _loadError = children.isEmpty ? 'The server returned no students.' : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Highest level that EVERY selected student has unlocked for the game.
  Future<void> _loadUnlockedLevels() async {
    final code = _activityCode;
    final ids = _selectedChildIds.toList();
    if (code == null || ids.isEmpty) {
      if (mounted) setState(() => _maxUnlockedLevel = 3);
      return;
    }
    var allowed = 3;
    try {
      final activityId = await ActivityProgressService.getActivityId(code);
      if (activityId != null) {
        final rows = await supabase
            .from('activity_progress')
            .select('child_id, unlocked_level')
            .eq('activity_id', activityId)
            .inFilter('child_id', ids);
        final byChild = {
          for (final r in List<Map<String, dynamic>>.from(rows))
            r['child_id'].toString():
            ((r['unlocked_level'] as num?)?.toInt() ?? 1).clamp(1, 3),
        };
        for (final id in ids) {
          final lv = byChild[id] ?? 1; // never played = Level 1 only
          if (lv < allowed) allowed = lv;
        }
      }
    } catch (e) {
      debugPrint('[CreateAssignment] could not load unlocked levels: $e');
    }
    if (!mounted) return;
    setState(() {
      _maxUnlockedLevel = allowed;
      if (_level > allowed) _level = allowed;
    });
  }

  Widget _levelButton(int n, void Function(VoidCallback) pick) {
    final locked = n > _maxUnlockedLevel;
    final selected = _level == n;
    final btn = OutlinedButton(
      onPressed: locked ? null : () => pick(() => _level = n),
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? _accent.withOpacity(0.15) : null,
        foregroundColor: selected ? _accent : null,
        side: BorderSide(color: selected ? _accent : _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (locked) ...[
            const Icon(Icons.lock_outline, size: 14),
            const SizedBox(width: 4),
          ],
          Text('Level $n'),
        ],
      ),
    );
    if (!locked) return btn;
    return Tooltip(
      message: 'Not unlocked yet',
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(milliseconds: 1500),
      child: IgnorePointer(child: btn),
    );
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final ids = _selectedChildIds.toList();
    if (_activityCode != null) {
      final before = _level;
      await _loadUnlockedLevels();
      if (_level != before) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Not every selected student has unlocked Level '
                '$before, so it was changed to Level $_level. Tap Assign again to confirm.')));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await TeacherAssignmentService.create(
        childIds: ids,
        activityCode: _activityCode,
        levelNumber: _level,
        note: _noteCtrl.text,
        dueDate: _dueDate,
        title: _titleCtrl.text,
        link: _link,
        points: int.tryParse(_pointsCtrl.text.trim()),
        fileUrl: _file?.url,
        fileName: _file?.name,
        requiresSubmission: _requireSubmission,
      );
      if (!mounted) return;
      final n = ids.length;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Assigned ${_assignedName()} to $n ${n == 1 ? 'student' : 'students'}.'),
      ));
      // Back to the dashboard's Assignments tab, which lists it.
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("Couldn't save the assignment: $e"),
      ));
    }
  }

  String _assignedName() {
    final title = _titleCtrl.text.trim();
    if (title.isNotEmpty) return title;
    if (_activityCode != null) return activityDisplayName(_activityCode!);
    return _file?.name ?? 'the link';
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

  Future<void> _addLink() async {
    final ctrl = TextEditingController(text: _link ?? '');
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Link'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: _input('https://...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    ctrl.dispose();
    if (url != null) setState(() => _link = url.isEmpty ? null : url);
  }

  Future<void> _uploadFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'txt', 'png', 'jpg', 'jpeg'],
      withData: true,
    );
    final picked = result?.files.firstOrNull;
    final bytes = picked?.bytes;
    if (picked == null || bytes == null) return;
    setState(() => _uploading = true);
    try {
      final f = await TeacherAssignmentService.uploadFile(picked.name, bytes);
      if (mounted) setState(() => _file = f);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't upload the file: $e")));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pickGame() async {
    await _loadUnlockedLevels();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void pick(VoidCallback f) {
            setState(f);
            setSheet(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('🧩 Dyssist Game',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final code in TeacherAssignmentService.assignableActivities)
                        ChoiceChip(
                          label: Text(activityDisplayName(code)),
                          selected: _activityCode == code,
                          selectedColor: _accent.withOpacity(0.15),
                          onSelected: (_) {
                            pick(() => _activityCode = code);
                            _loadUnlockedLevels().then((_) {
                              if (ctx.mounted) setSheet(() {});
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _label('Level'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final n in [1, 2, 3])
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: n < 3 ? 8 : 0),
                            child: _levelButton(n, pick),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF0F4F8)),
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
                              _detailsCard(),
                              const SizedBox(height: 16),
                              _materialsCard(),
                              const SizedBox(height: 16),
                              _assignToCard(),
                              const SizedBox(height: 16),
                              _dueAndPointsCard(),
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
      color: ThemedColors.bg(Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              ),
              child: Icon(Icons.arrow_back, size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Create Assignment',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          ),
          GestureDetector(
            onTap: () {
              if (_canSubmit) {
                _submit();
                return;
              }
              final reason = _missingReason;
              if (reason != null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              decoration: BoxDecoration(
                color: _canSubmit ? _accent : ThemedColors.bg(const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_saving ? 'Saving…' : 'Assign',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _canSubmit ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF9CA3AF)))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Assignment Title'),
          const SizedBox(height: 10),
          TextField(controller: _titleCtrl, decoration: _input('e.g., Phonics Practice Module')),
          const SizedBox(height: 18),
          _label('Instructions (Optional)'),
          const SizedBox(height: 10),
          TextField(
            controller: _noteCtrl,
            maxLines: 4,
            decoration: _input('Add any special instructions for students...'),
          ),
        ],
      ),
    );
  }

  Widget _materialsCard() {
    final game = _activityCode == null ? null : '${activityDisplayName(_activityCode!)} · L$_level';
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add Materials',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _materialTile(
                  icon: _uploading ? Icons.hourglass_top : Icons.attach_file,
                  iconBg: ThemedColors.bg(const Color(0xFFE0E7FF)),
                  iconColor: _accent,
                  title: '📄 Upload File',
                  subtitle: _uploading ? 'Uploading…' : _file?.name ?? 'PDF, DOC, etc.',
                  selected: _file != null,
                  onTap: _uploading ? () {} : _uploadFile,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _materialTile(
                  icon: Icons.link,
                  iconBg: ThemedColors.bg(const Color(0xFFDBEAFE)),
                  iconColor: ThemedColors.bg(const Color(0xFF3B82F6)),
                  title: '🔗 Add Link',
                  subtitle: _link ?? 'External resource',
                  selected: _link != null,
                  onTap: _addLink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _materialTile(
                  icon: Icons.sports_esports_outlined,
                  iconBg: ThemedColors.bg(const Color(0xFFF3E8FF)),
                  iconColor: ThemedColors.bg(const Color(0xFF9333EA)),
                  title: '🧩 Dyssist Game',
                  subtitle: game ?? 'From library',
                  selected: game != null,
                  onTap: _pickGame,
                ),
              ),
            ],
          ),
          if (_file != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.description_outlined, size: 18, color: ThemedColors.fg(const Color(0xFF6B7280))),
                const SizedBox(width: 6),
                Expanded(child: Text(_file!.name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF333333))))),
                GestureDetector(
                  onTap: () => setState(() => _file = null),
                  child: Icon(Icons.close, size: 18, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: _requireSubmission ? ThemedColors.bg(const Color(0xFFE0E7FF)) : ThemedColors.bg(const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _requireSubmission ? _accent : _border, width: 2),
            ),
            child: SwitchListTile(
              value: _requireSubmission,
              activeColor: _accent,
              onChanged: (v) => setState(() => _requireSubmission = v),
              title: Text('📤 Students submit a file',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              subtitle: Text('They upload their work and you can open it from the assignment.',
                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ),
          ),
          if (!_hasMaterial) ...[
            const SizedBox(height: 10),
            Text('Add a file, a link or a Dyssist game, or ask students to submit a file.',
                style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
          ],
        ],
      ),
    );
  }

  Widget _materialTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? ThemedColors.bg(const Color(0xFFEEF2FF)) : ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? _accent : ThemedColors.line(const Color(0xFFD1D5DB)), width: 2),
        ),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: iconColor, size: 26),
            ),
            const SizedBox(height: 10),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
            const SizedBox(height: 2),
            Text(subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12,
                    color: selected ? _accent : ThemedColors.fg(const Color(0xFF6B7280)),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
          ],
        ),
      ),
    );
  }

  Widget _assignToCard() {
    final scope = _scopeGroup;
    final people = _scopeChildren;
    final total = people.length;
    final countText = '$total ${total == 1 ? 'student' : 'students'}';
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Assign To'),
          const SizedBox(height: 12),
          if (_loadError != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFFEF2F2)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ThemedColors.line(const Color(0xFFFCA5A5))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text("Couldn't load students: $_loadError",
                        style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFFB91C1C)))),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _loading = true);
                      _load();
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          if (scope == null)
            _audienceOption(
              emoji: '👥',
              title: 'Whole Class',
              subtitle: countText,
              selected: _audience == _Audience.wholeClass,
              onTap: () => setState(() => _audience = _Audience.wholeClass),
            )
          else
            _audienceOption(
              emoji: '📗',
              title: scope.name,
              subtitle: 'Group · $countText',
              selected: _audience == _Audience.group,
              onTap: () => setState(() {
                _audience = _Audience.group;
                _groupId = scope.id;
              }),
            ),
          _audienceOption(
            emoji: '👤',
            title: 'Select Individual Students',
            subtitle: _audience == _Audience.individual && _pickedChildIds.isNotEmpty
                ? '${_pickedChildIds.length} selected'
                : 'Choose specific',
            selected: _audience == _Audience.individual,
            onTap: () => setState(() => _audience = _Audience.individual),
          ),
          if (_audience == _Audience.individual) ...[
            const SizedBox(height: 6),
            if (people.isEmpty)
              Text('No students found.', style: TextStyle(color: ThemedColors.fg(const Color(0xFF6B7280))))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in people)
                    FilterChip(
                      label: Text(c['name']?.toString() ?? 'Student'),
                      selected: _pickedChildIds.contains(_idOf(c)),
                      selectedColor: _accent.withOpacity(0.15),
                      onSelected: (on) => setState(() {
                        on ? _pickedChildIds.add(_idOf(c)) : _pickedChildIds.remove(_idOf(c));
                      }),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _audienceOption({
    required String emoji,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? ThemedColors.bg(const Color(0xFFE0E7FF)) : ThemedColors.bg(const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? _accent : _border, width: 2),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$emoji $title',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
            if (selected)
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(color: _accent, shape: BoxShape.circle),
                child: Icon(Icons.check, color: ThemedColors.fg(Colors.white), size: 16),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dueAndPointsCard() {
    return _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('📅 Due Date'),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _border, width: 2),
                    ),
                    child: Text(
                      _dueDate == null ? 'Pick a date' : DateFormat('MMM d, yyyy').format(_dueDate!),
                      style: TextStyle(
                          fontSize: 14,
                          color: _dueDate == null ? ThemedColors.fg(const Color(0xFF9CA3AF)) : ThemedColors.fg(const Color(0xFF333333))),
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
                const SizedBox(height: 10),
                TextField(
                  controller: _pointsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _input('100'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _border, width: 2),
      ),
      child: child,
    );
  }

  Widget _label(String text) => Text(text,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF4B5563))));

  InputDecoration _input(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _border, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _accent, width: 2),
        ),
      );
}
