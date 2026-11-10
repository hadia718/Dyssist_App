import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app_router.dart';
import '../../services/messaging_service.dart';
import '../../services/supabase_client.dart';
import '../../theme/themed_colors.dart';

const _avatarPalette = <Color>[
  Color(0xFF9B7BB3),
  Color(0xFF5B9BD5),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF6366F1),
];

Color _colorFor(String id) =>
    _avatarPalette[id.hashCode.abs() % _avatarPalette.length];

String _timeLabel(DateTime? t) {
  if (t == null) return '';
  final l = t.toLocal();
  final now = DateTime.now();
  if (l.year == now.year && l.month == now.month && l.day == now.day) {
    return DateFormat.jm().format(l);
  }
  return DateFormat.MMMd().format(l);
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class TeacherDirectoryScreen extends StatefulWidget {
  const TeacherDirectoryScreen({super.key});

  @override
  State<TeacherDirectoryScreen> createState() => _TeacherDirectoryScreenState();
}

class _TeacherDirectoryScreenState extends State<TeacherDirectoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<ChatLink> _links = [];
  List<TeacherListing> _teachers = [];
  List<ChildSummary> _children = [];
  String _query = '';

  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    final uid = supabase.auth.currentUser?.id;
    if (uid != null) {
      _channel = supabase
          .channel('parent-links-$uid')
          .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'teacher_links',
        callback: (_) => _load(silent: true),
      )
          .subscribe();
    }
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) supabase.removeChannel(ch);
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final r = await Future.wait<Object>([
        MessagingService.myLinks(),
        MessagingService.fetchDirectory(),
        MessagingService.myChildren(),
      ]);
      if (!mounted) return;
      setState(() {
        _links = r[0] as List<ChatLink>;
        _teachers = r[1] as List<TeacherListing>;
        _children = r[2] as List<ChildSummary>;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<TeacherListing> get _filteredTeachers {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _teachers;
    return _teachers.where((t) {
      final hay = [t.name, t.specialization, t.school, t.qualifications]
          .whereType<String>()
          .join(' ')
          .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  String? _statusForTeacher(String teacherId) {
    final mine = _links.where((l) => l.teacherId == teacherId);
    if (mine.any((l) => l.isAccepted)) return 'Connected';
    if (mine.any((l) => l.isPending)) return 'Requested';
    return null;
  }

  // ─── Actions ──────────────────────────────────────────────
  void _openChat(ChatLink l) {
    Navigator.pushNamed(
      context,
      AppRoutes.teacherConsultation,
      arguments: {'link': l},
    ).then((_) => _load(silent: true));
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes,
                  style: TextStyle(color: ThemedColors.fg(Color(0xFFEF4444))))),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _cancelRequest(ChatLink l) async {
    if (!await _confirm('Cancel request?',
        'Cancel your request to ${l.teacherName} for ${l.childName}?', 'Cancel request')) {
      return;
    }
    try {
      await MessagingService.respond(l.linkId, 'cancel');
      _snack('Request cancelled');
      await _load(silent: true);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _unlink(ChatLink l) async {
    if (!await _confirm(
        'Unlink teacher?',
        '${l.teacherName} will no longer be connected to ${l.childName}, and you will not be able to send new messages.',
        'Unlink')) {
      return;
    }
    try {
      await MessagingService.respond(l.linkId, 'unlink');
      _snack('Teacher unlinked');
      await _load(silent: true);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _openTeacher(TeacherListing t) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TeacherSheet(
        teacher: t,
        children: _children,
        links: _links.where((l) => l.teacherId == t.id).toList(),
      ),
    );
    if (sent == true) {
      _snack('Request sent. You will be notified when the teacher responds.');
      await _load(silent: true);
      if (mounted) _tabs.animateTo(0);
    }
  }

  // ─── BUILD ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8FAFC)),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Container(
              color: ThemedColors.bg(Colors.white),
              child: TabBar(
                controller: _tabs,
                labelColor: ThemedColors.fg(const Color(0xFF6366F1)),
                unselectedLabelColor: ThemedColors.fg(const Color(0xFF6B7280)),
                indicatorColor: const Color(0xFF6366F1),
                labelStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                tabs: const [
                  Tab(text: 'My Teachers'),
                  Tab(text: 'Find Teachers'),
                ],
              ),
            ),
            Divider(height: 1, color: ThemedColors.line(Color(0xFFE5E7EB))),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _buildError()
                  : TabBarView(
                controller: _tabs,
                children: [_buildMyTeachers(), _buildFind()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      color: ThemedColors.bg(Colors.white),
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 12),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFF2D3748)), size: 24),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Messages',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(Color(0xFF333333)))),
                SizedBox(height: 2),
                Text('Your child\'s teachers and support team',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, size: 40, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                  const SizedBox(height: 12),
                  Text(_error ?? 'Something went wrong',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ThemedColors.fg(Color(0xFF6B7280)))),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _load, child: const Text('Try again')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── TAB 1: MY TEACHERS ───────────────────────────────────
  Widget _buildMyTeachers() {
    final accepted = _links.where((l) => l.isAccepted).toList();
    final pending = _links.where((l) => l.isPending).toList();
    final declined = _links.where((l) => l.isDeclined).toList();

    if (_links.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 40),
            const Center(child: Text('🌱', style: TextStyle(fontSize: 56))),
            const SizedBox(height: 16),
            Text('Learning independently',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ThemedColors.fg(Color(0xFF333333)))),
            const SizedBox(height: 8),
            Text(
              'Your child is not connected to a teacher yet. That is completely fine. You can connect with a teacher whenever you like.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, height: 1.5, color: ThemedColors.fg(Color(0xFF6B7280))),
            ),
            const SizedBox(height: 24),
            Center(
              child: ElevatedButton.icon(
                onPressed: () => _tabs.animateTo(1),
                icon: const Icon(Icons.search),
                label: const Text('Find a teacher'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                  foregroundColor: ThemedColors.fg(Colors.white),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          if (accepted.isNotEmpty) ...[
            _sectionLabel('Connected'),
            for (final l in accepted) _linkCard(l),
          ],
          if (pending.isNotEmpty) ...[
            _sectionLabel('Waiting for approval'),
            for (final l in pending) _linkCard(l),
          ],
          if (declined.isNotEmpty) ...[
            _sectionLabel('Declined'),
            for (final l in declined) _linkCard(l),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Text(text.toUpperCase(),
        style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: ThemedColors.fg(Color(0xFF9CA3AF)))),
  );

  Widget _linkCard(ChatLink l) {
    final color = _colorFor(l.teacherId);
    final subtitle = l.isAccepted
        ? (l.lastPreview.isNotEmpty ? l.lastPreview : 'Say hello 👋')
        : l.isPending
        ? 'Request sent'
        : 'The teacher declined this request';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: l.isAccepted ? () => _openChat(l) : null,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                    color: ThemedColors.bg(Colors.black).withOpacity(0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: Row(
              children: [
                _avatar(initialsOf(l.teacherName), color, 52, url: l.teacherAvatarUrl),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.teacherName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: l.unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 2),
                      Text(
                          'For ${ChildSummary(id: l.childId, name: l.childName, avatar: l.childAvatar).emoji} ${l.childName}'
                              '${l.teacherSpecialization != null ? ' · ${l.teacherSpecialization}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: l.unreadCount > 0
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: l.unreadCount > 0
                                  ? const Color(0xFF4B5563)
                                  : const Color(0xFF6B7280))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (l.isAccepted)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_timeLabel(l.lastAt),
                          style: TextStyle(
                              fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
                      const SizedBox(height: 6),
                      if (l.unreadCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFEF4444)),
                              borderRadius: BorderRadius.circular(999)),
                          child: Text('${l.unreadCount}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ThemedColors.fg(Colors.white))),
                        )
                      else
                        const SizedBox(height: 18),
                    ],
                  ),
                if (l.isAccepted)
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert,
                        size: 20, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                    onSelected: (v) {
                      if (v == 'unlink') _unlink(l);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'unlink', child: Text('Unlink teacher')),
                    ],
                  ),
                if (l.isPending)
                  TextButton(
                      onPressed: () => _cancelRequest(l),
                      child: const Text('Cancel')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── TAB 2: FIND TEACHERS ─────────────────────────────────
  Widget _buildFind() {
    final list = _filteredTeachers;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Search by name, specialty or school',
              prefixIcon: Icon(Icons.search, color: ThemedColors.fg(Color(0xFF9CA3AF))),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _query = '');
                  }),
              filled: true,
              fillColor: ThemedColors.bg(Colors.white),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: ThemedColors.line(Color(0xFFE2E8F0)))),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: ThemedColors.line(Color(0xFFE2E8F0)))),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(silent: true),
            child: list.isEmpty
                ? ListView(
              padding: const EdgeInsets.all(32),
              children: [
                const SizedBox(height: 40),
                const Center(
                    child: Text('🔍', style: TextStyle(fontSize: 48))),
                const SizedBox(height: 12),
                Text(
                    _teachers.isEmpty
                        ? 'No teachers have joined the directory yet.'
                        : 'No teachers match your search.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 15, color: ThemedColors.fg(Color(0xFF6B7280)))),
              ],
            )
                : ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              itemCount: list.length,
              itemBuilder: (_, i) => _teacherCard(list[i]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _teacherCard(TeacherListing t) {
    final color = _colorFor(t.id);
    final status = _statusForTeacher(t.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openTeacher(t),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                    color: ThemedColors.bg(Colors.black).withOpacity(0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar(t.initials, color, 52, url: t.avatarUrl),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ThemedColors.fg(Color(0xFF333333)))),
                      if (t.specialization != null) ...[
                        const SizedBox(height: 2),
                        Text(t.specialization!,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: color)),
                      ],
                      if (t.school != null) ...[
                        const SizedBox(height: 2),
                        Text(t.school!,
                            style: TextStyle(
                                fontSize: 13, color: ThemedColors.fg(Color(0xFF6B7280)))),
                      ],
                      if (t.qualifications != null) ...[
                        const SizedBox(height: 6),
                        Text(t.qualifications!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                height: 1.3,
                                color: ThemedColors.fg(Color(0xFF6B7280)))),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (status != null)
                            _pill(status, const Color(0xFF10B981)),
                          if (!t.acceptingRequests)
                            _pill('Not accepting requests', const Color(0xFF9CA3AF)),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right,
                    color: ThemedColors.fg(Color(0xFF9CA3AF)), size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(text,
        style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600, color: color)),
  );
}
Widget _avatar(String initials, Color color, double size, {String? url}) =>
    Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        shape: BoxShape.circle,
        image: url != null
            ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
            : null,
      ),
      child: url != null
          ? null
          : Center(
        child: Text(initials,
            style: TextStyle(
                fontSize: size * 0.36,
                fontWeight: FontWeight.w700,
                color: color)),
      ),
    );

// ─────────────────────────────────────────
// Teacher detail + request sheet
// ─────────────────────────────────────────
class _TeacherSheet extends StatefulWidget {
  final TeacherListing teacher;
  final List<ChildSummary> children;
  final List<ChatLink> links; // links with THIS teacher only

  const _TeacherSheet({
    required this.teacher,
    required this.children,
    required this.links,
  });

  @override
  State<_TeacherSheet> createState() => _TeacherSheetState();
}

class _TeacherSheetState extends State<_TeacherSheet> {
  final _noteCtrl = TextEditingController();
  final Set<String> _selected = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final free = widget.children.where((c) => _blockedLabel(c.id) == null);
    if (free.length == 1) _selected.add(free.first.id);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  /// Why a child cannot be requested right now (null = can be requested).
  String? _blockedLabel(String childId) {
    for (final l in widget.links) {
      if (l.childId != childId) continue;
      if (l.isAccepted) return 'Already connected';
      if (l.isPending) return 'Request sent';
    }
    return null;
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    _toast('Copied');
  }

  Future<void> _launch(Uri uri, String fallbackCopy) async {
    try {
      final ok = await launchUrl(uri);
      if (!ok) await _copy(fallbackCopy);
    } catch (_) {
      await _copy(fallbackCopy);
    }
  }

  Future<void> _send() async {
    if (_selected.isEmpty) return;
    setState(() => _sending = true);
    var ok = 0;
    String? firstError;
    for (final childId in _selected) {
      try {
        await MessagingService.requestLink(
          childId: childId,
          teacherId: widget.teacher.id,
          note: _noteCtrl.text,
        );
        ok++;
      } catch (e) {
        firstError ??= e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (firstError != null) _toast(firstError);
    if (ok > 0) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.teacher;
    final color = _colorFor(t.id);
    final canRequest = t.acceptingRequests && widget.children.isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 4,
                  decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _avatar(t.initials, color, 64, url: t.avatarUrl),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name,
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: ThemedColors.fg(Color(0xFF333333)))),
                        if (t.specialization != null)
                          Text(t.specialization!,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: color)),
                        if (t.school != null)
                          Text(t.school!,
                              style: TextStyle(
                                  fontSize: 13, color: ThemedColors.fg(Color(0xFF6B7280)))),
                      ],
                    ),
                  ),
                ],
              ),
              if (t.bio != null) ...[
                const SizedBox(height: 16),
                Text(t.bio!,
                    style: TextStyle(
                        fontSize: 14, height: 1.5, color: ThemedColors.fg(Color(0xFF4B5563)))),
              ],
              const SizedBox(height: 16),
              if (t.qualifications != null)
                _infoRow(Icons.school_outlined, 'Qualifications', t.qualifications!),
              if (t.yearsExperience != null)
                _infoRow(Icons.work_outline, 'Experience',
                    '${t.yearsExperience} ${t.yearsExperience == 1 ? 'year' : 'years'}'),
              if (t.grades.isNotEmpty)
                _infoRow(Icons.groups_outlined, 'Grades taught', t.grades.join(', ')),
              if (t.email != null)
                _contactRow(Icons.email_outlined, t.email!,
                        () => _launch(Uri(scheme: 'mailto', path: t.email!), t.email!)),
              if (t.phone != null)
                _contactRow(Icons.phone_outlined, t.phone!,
                        () => _launch(Uri(scheme: 'tel', path: t.phone!), t.phone!)),
              const Divider(height: 32),
              if (!t.acceptingRequests)
                Text('This teacher is not accepting new requests right now.',
                    style: TextStyle(fontSize: 14, color: ThemedColors.fg(Color(0xFF6B7280))))
              else if (widget.children.isEmpty)
                Text('Add a child profile first, then you can connect with a teacher.',
                    style: TextStyle(fontSize: 14, color: ThemedColors.fg(Color(0xFF6B7280))))
              else ...[
                  Text('Connect for which child?',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(Color(0xFF333333)))),
                  const SizedBox(height: 8),
                  for (final c in widget.children) _childTile(c),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _noteCtrl,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: InputDecoration(
                      hintText: 'Add a short note for the teacher (optional)',
                      filled: true,
                      fillColor: ThemedColors.bg(const Color(0xFFF9FAFB)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: ThemedColors.line(Color(0xFFE2E8F0)))),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: ThemedColors.line(Color(0xFFE2E8F0)))),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed:
                      (canRequest && _selected.isNotEmpty && !_sending) ? _send : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        foregroundColor: ThemedColors.fg(Colors.white),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _sending
                          ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                          : const Text('Send request',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The teacher must accept before you can message each other.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _childTile(ChildSummary c) {
    final blocked = _blockedLabel(c.id);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: _selected.contains(c.id),
      onChanged: blocked != null
          ? null
          : (v) => setState(() {
        if (v == true) {
          _selected.add(c.id);
        } else {
          _selected.remove(c.id);
        }
      }),
      title: Text('${c.emoji}  ${c.name}',
          style: TextStyle(fontSize: 15, color: ThemedColors.fg(Color(0xFF333333)))),
      subtitle: blocked == null
          ? null
          : Text(blocked,
          style: TextStyle(fontSize: 12, color: ThemedColors.fg(Color(0xFF10B981)))),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: ThemedColors.fg(const Color(0xFF6366F1))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 12, color: ThemedColors.fg(Color(0xFF9CA3AF)))),
              Text(value,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: ThemedColors.fg(Color(0xFF333333)))),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _contactRow(IconData icon, String value, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        onLongPress: () => _copy(value),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: ThemedColors.fg(const Color(0xFF6366F1))),
              const SizedBox(width: 12),
              Expanded(
                child: Text(value,
                    style: TextStyle(
                        fontSize: 14,
                        color: ThemedColors.fg(Color(0xFF2563EB)),
                        decoration: TextDecoration.underline)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.copy, size: 18, color: ThemedColors.fg(Color(0xFF9CA3AF))),
                onPressed: () => _copy(value),
              ),
            ],
          ),
        ),
      );
}