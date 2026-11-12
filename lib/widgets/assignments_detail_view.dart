import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/notification_service.dart';
import '../services/recommendation_api_service.dart';
import '../services/teacher_assignment_service.dart';
import 'recommendation_card.dart';

import '../theme/themed_colors.dart';
import 'shrink_to_fit.dart';

// ─── Filter ───────────────────────────────────────────────────────────────────

enum AssignmentFilter { all, pending, complete, overdue }

extension AssignmentFilterLabel on AssignmentFilter {
  String get label {
    switch (this) {
      case AssignmentFilter.all:      return 'All';
      case AssignmentFilter.pending:  return 'To Do';
      case AssignmentFilter.complete: return 'Complete';
      case AssignmentFilter.overdue:  return 'Overdue';
    }
  }
}

// ─── Widget ───────────────────────────────────────────────────────────────────

/// The parent's assignment tracker. Shows every teacher assignment for the
/// child (pending and done) from the server, not sample data.
///
/// Deep link: pass [initialAssignmentId] (a notification's id) and that card
/// opens expanded, is highlighted and scrolled into view. The notification is
/// marked read at the same time.
///
/// With no [childId] and no link (a teacher opening it) it lists the
/// teacher's own assignments instead.
class AssignmentsDetailView extends StatefulWidget {
  final VoidCallback onBack;
  final String? childId;
  final String? childName;
  final String? initialAssignmentId;

  const AssignmentsDetailView({
    super.key,
    required this.onBack,
    this.childId,
    this.childName,
    this.initialAssignmentId,
  });

  @override
  State<AssignmentsDetailView> createState() => _AssignmentsDetailViewState();
}

class _AssignmentsDetailViewState extends State<AssignmentsDetailView>
    with SingleTickerProviderStateMixin {
  final Set<String> _expanded = {};
  final Map<String, GlobalKey> _keys = {};
  AssignmentFilter _filter = AssignmentFilter.all;

  List<TeacherAssignment> _items = const [];
  bool _loading = true;
  String? _error;
  bool _linkedMissing = false;
  String? _childId;
  String? _childName;

  Recommendation? _recommendation;
  late final AnimationController _headerAnim;
  late final Animation<Offset> _headerSlide;
  late final Animation<double> _headerFade;

  bool get _teacherMode => _childId == null || _childId!.isEmpty;

  @override
  void initState() {
    super.initState();
    _childId = widget.childId;
    _childName = widget.childName;
    _headerAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
    _headerSlide = Tween<Offset>(begin: const Offset(0, -0.4), end: Offset.zero)
        .animate(CurvedAnimation(parent: _headerAnim, curve: Curves.easeOut));
    _headerFade = CurvedAnimation(parent: _headerAnim, curve: Curves.easeOut);
    _load();
  }

  @override
  void dispose() {
    _headerAnim.dispose();
    super.dispose();
  }

  // ── Data ────────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final linkId = widget.initialAssignmentId;

      // Opened from a notification with no child in context: find the child
      // from the assignment itself.
      if (_teacherMode && linkId != null) {
        final one = await TeacherAssignmentService.byId(linkId);
        if (one != null) {
          _childId = one.childId;
          _childName ??= one.childName;
        }
      }

      final List<TeacherAssignment> list = _teacherMode
          ? [...await TeacherAssignmentService.mine()]
          : [...await TeacherAssignmentService.allForChild(_childId!)];

      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
        if (linkId != null) {
          final hit = list.any((a) => a.id == linkId);
          _linkedMissing = !hit;
          if (hit) {
            _expanded.add(linkId);
            // A linked card must be visible: drop a filter that would hide it.
            _filter = AssignmentFilter.all;
          }
        }
      });

      if (linkId != null) {
        NotificationService.markAsRead(linkId);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _keys[linkId]?.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(ctx,
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOut,
                alignment: 0.1);
          }
        });
      }

      if (!_teacherMode) _loadRecommendation();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Cached recommendation only; opening a screen never recomputes one.
  Future<void> _loadRecommendation() async {
    final id = _childId;
    if (id == null || id.isEmpty) return;
    final rec = await RecommendationApiService.fetch(id);
    if (!mounted) return;
    setState(() => _recommendation = rec);
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    final ok = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that file or link.')),
      );
    }
  }

  // ── Derived ─────────────────────────────────────────────────────────────────

  bool _matches(TeacherAssignment a) {
    switch (_filter) {
      case AssignmentFilter.all:      return true;
      case AssignmentFilter.pending:  return !a.isDone;
      case AssignmentFilter.complete: return a.isDone;
      case AssignmentFilter.overdue:  return a.isOverdue;
    }
  }

  List<TeacherAssignment> get _filtered => _items.where(_matches).toList();

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final total    = _items.length;
    final complete = _items.where((a) => a.isDone).length;
    final overdue  = _items.where((a) => a.isOverdue).length;
    final pending  = _items.where((a) => !a.isDone).length;

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                const SizedBox(height: 24),
                _AnimatedSection(
                  delay: const Duration(milliseconds: 100),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 2.2,
                    children: [
                      _StatCard(
                          label: 'Total Assignments',
                          value: '$total',
                          bg: ThemedColors.bg(const Color(0xFFFFFFFF)),
                          textColor: ThemedColors.fg(const Color(0xFF2D3748)),
                          labelColor: ThemedColors.fg(const Color(0xFF718096))),
                      _StatCard(
                          label: 'Complete',
                          value: '$complete',
                          bg: ThemedColors.bg(const Color(0xFFE6F9F0)),
                          textColor: ThemedColors.bg(const Color(0xFF48BB78)),
                          labelColor: ThemedColors.bg(const Color(0xFF48BB78))),
                      _StatCard(
                          label: 'To Do',
                          value: '$pending',
                          bg: ThemedColors.bg(const Color(0xFFEEF2FF)),
                          textColor: ThemedColors.bg(const Color(0xFF6366F1)),
                          labelColor: ThemedColors.bg(const Color(0xFF6366F1))),
                      _StatCard(
                          label: 'Overdue',
                          value: '$overdue',
                          bg: ThemedColors.bg(const Color(0xFFFEF2F2)),
                          textColor: ThemedColors.bg(const Color(0xFFEF4444)),
                          labelColor: ThemedColors.bg(const Color(0xFFEF4444))),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _filterTabs(),
                const SizedBox(height: 16),
                if (_recommendation != null) ...[
                  RecommendationCard(
                    recommendation: _recommendation!,
                    audience: RecommendationAudience.parent,
                    childId: _childId,
                    childName: _childName,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_linkedMissing)
                  _banner('That assignment is no longer available. The teacher may have removed it.'),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  _errorState()
                else if (_filtered.isEmpty)
                  _emptyState()
                else
                  ..._filtered.map((a) {
                    final key = _keys.putIfAbsent(a.id, () => GlobalKey());
                    return Padding(
                      key: key,
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _AssignmentCard(
                        assignment: a,
                        highlighted: a.id == widget.initialAssignmentId,
                        isExpanded: _expanded.contains(a.id),
                        showChild: _teacherMode,
                        onToggle: () => setState(() {
                          _expanded.contains(a.id)
                              ? _expanded.remove(a.id)
                              : _expanded.add(a.id);
                        }),
                        onOpen: _open,
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return SlideTransition(
      position: _headerSlide,
      child: FadeTransition(
        opacity: _headerFade,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: widget.onBack,
              icon: Icon(Icons.arrow_back,
                  size: 22, color: ThemedColors.fg(const Color(0xFF2D3748))),
              label: Text('Back',
                  style: TextStyle(
                      fontSize: 16, color: ThemedColors.fg(const Color(0xFF2D3748)))),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
            ),
            const SizedBox(height: 8),
            Text('All Assignments',
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF2D3748)))),
            const SizedBox(height: 4),
            Text(
              _teacherMode
                  ? 'Everything you have assigned and who has finished it'
                  : 'What the teacher set${(_childName ?? '').isEmpty ? '' : ' for $_childName'}, and how it is going',
              style: TextStyle(
                  fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterTabs() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: AssignmentFilter.values.map((f) {
          final active = _filter == f;
          final color = f == AssignmentFilter.complete
              ? const Color(0xFF48BB78)
              : f == AssignmentFilter.overdue
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF6366F1);
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => setState(() => _filter = f),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: active ? color.withOpacity(0.12) : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Text(f.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      color: active
                          ? ThemedColors.fg(color)
                          : ThemedColors.fg(const Color(0xFF718096)),
                    )),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _banner(String text) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFFEF3C7)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF92400E)))),
      );

  Widget _emptyState() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Column(children: [
            const Text('📭', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 10),
            Text(
              _items.isEmpty
                  ? 'No assignments yet. When a teacher sets one, it shows up here.'
                  : 'Nothing in this filter.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096))),
            ),
          ]),
        ),
      );

  Widget _errorState() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Column(children: [
            Text('Could not load assignments.\n${_error ?? ''}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096)))),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Try again')),
          ]),
        ),
      );
}

// ─── Stat Card ────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color bg;
  final Color textColor;
  final Color labelColor;

  const _StatCard({
    required this.label,
    required this.value,
    required this.bg,
    required this.textColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: ShrinkToFit(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: labelColor)),
            Text(value,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: textColor)),
          ],
        ),
      ),
    );
  }
}

// ─── Assignment Card ──────────────────────────────────────────────────────────

class _AssignmentCard extends StatelessWidget {
  final TeacherAssignment assignment;
  final bool isExpanded;
  final bool highlighted;
  final bool showChild;
  final VoidCallback onToggle;
  final void Function(String url) onOpen;

  const _AssignmentCard({
    required this.assignment,
    required this.isExpanded,
    required this.highlighted,
    required this.showChild,
    required this.onToggle,
    required this.onOpen,
  });

  static final _date = DateFormat('MMM d, y');

  @override
  Widget build(BuildContext context) {
    final a = assignment;
    final Color statusColor = a.isDone
        ? const Color(0xFF10B981)
        : a.isOverdue
            ? const Color(0xFFEF4444)
            : const Color(0xFF6366F1);
    final String statusLabel = a.isDone ? 'Done' : (a.isOverdue ? 'Overdue' : 'To do');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: highlighted
            ? Border.all(color: ThemedColors.line(const Color(0xFFF97316)), width: 2)
            : null,
        boxShadow: [
          BoxShadow(
              color: ThemedColors.bg(Colors.black).withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggle,
            child: Row(
              children: [
                Expanded(
                  child: Text(a.displayTitle,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(statusLabel,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(statusColor))),
                ),
                Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: ThemedColors.fg(const Color(0xFF6B7280))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              if (showChild && (a.childName ?? '').isNotEmpty)
                _InfoChip(label: 'Student', value: a.childName!),
              if (!a.isMaterialOnly) _InfoChip(label: 'Game', value: a.activityLabel),
              if (a.dueDate != null) _InfoChip(label: 'Due', value: _date.format(a.dueDate!)),
              if (a.points != null) _InfoChip(label: 'Points', value: '${a.points}'),
            ],
          ),
          if (isExpanded) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
            const SizedBox(height: 12),
            if ((a.teacherName ?? '').isNotEmpty) _line('From', a.teacherName!),
            _line('Assigned', _date.format(a.createdAt.toLocal())),
            if (a.note != null) _line('Teacher note', a.note!),
            if (a.isDone && (a.submittedAt ?? a.completedAt) != null)
              _line(a.requiresSubmission ? 'Handed in' : 'Completed',
                  _date.format((a.submittedAt ?? a.completedAt)!.toLocal())),
            if (a.requiresSubmission && !a.isDone)
              _line('Waiting for', 'Your child to upload their work'),
            if (!a.isMaterialOnly && !a.isDone)
              _line('How it is finished', 'Your child plays this game; it counts automatically'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (a.fileUrl != null)
                  _btn('📄 ${a.fileName ?? 'Open file'}', () => onOpen(a.fileUrl!)),
                if (a.link != null) _btn('🔗 Open link', () => onOpen(a.link!)),
                if (a.submissionUrl != null)
                  _btn('📤 ${a.submissionName ?? 'View submitted work'}',
                      () => onOpen(a.submissionUrl!)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: RichText(
          text: TextSpan(
            style: TextStyle(
                fontSize: 13, height: 1.5, color: ThemedColors.fg(const Color(0xFF4A5568))),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: value),
            ],
          ),
        ),
      );

  Widget _btn(String text, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFE0E7FF)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(text,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF4338CA)))),
        ),
      );
}

// ─── Info Chip ────────────────────────────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final String label;
  final String value;

  const _InfoChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
        children: [
          TextSpan(text: '$label: '),
          TextSpan(
            text: value,
            style: TextStyle(
                fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))),
          ),
        ],
      ),
    );
  }
}

// ─── Animated Section ─────────────────────────────────────────────────────────

class _AnimatedSection extends StatefulWidget {
  final Widget child;
  final Duration delay;

  const _AnimatedSection({required this.child, required this.delay});

  @override
  State<_AnimatedSection> createState() => _AnimatedSectionState();
}

class _AnimatedSectionState extends State<_AnimatedSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(widget.delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}
