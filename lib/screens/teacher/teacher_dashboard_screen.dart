import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../widgets/class_ai_chat.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../../widgets/teacher_messages_tab.dart';
import '../../widgets/teacher_side_nav.dart';
import 'assignment_details_screen.dart';
import '../../widgets/assignments_detail_view.dart';
import 'create_assignment_screen.dart';
import 'package:intl/intl.dart';
import '../../services/teacher_assignment_service.dart';
import '../../services/notification_service.dart';
import '../../services/messaging_service.dart';
import '../../services/parent_profile_service.dart';
import '../shared/chat_room_screen.dart';
import '../../theme/themed_colors.dart';
import '../../services/activity_report.dart';
import '../../services/assignment_report_notifier.dart';
import '../../widgets/report_download_button.dart';
import '../../services/session_report_loader.dart';
import '../../widgets/recent_activity_card.dart';
// ─── Data Models ─────────────────────────────────────────────────────────────

class _Student {
  final int id;
  final String name;
  final int age;
  final int grade;
  final int progress;
  final String status;
  final String lastActive;
  final String email;
  final String avatar;
  final int groupId;

  const _Student({
    required this.id,
    required this.name,
    required this.age,
    required this.grade,
    required this.progress,
    required this.status,
    required this.lastActive,
    required this.email,
    required this.avatar,
    required this.groupId,
  });
}

// AFTER
class _Group {
  final String id;
  final String name;
  final int studentCount;
  final int avgProgress;
  final Color color;
  final String emoji;

  const _Group({
    required this.id,
    required this.name,
    required this.studentCount,
    required this.avgProgress,
    required this.color,
    required this.emoji,
  });
}

/// One "New assignment" submit: the same game, level, note and due date
/// set for several students at once. The server stores one row per student,
/// so rows saved within a minute of each other are shown as one card.
class _AssignmentBatch {
  final List<TeacherAssignment> items;

  _AssignmentBatch(this.items);

  TeacherAssignment get first => items.first;
  int get completed => items.where((a) => a.isDone).length;
  int get total => items.length;
  bool get isCompleted => completed == total;

  String get students {
    final names = items.map((a) => a.childName ?? 'Student').toList();
    return names.length <= 3
        ? names.join(', ')
        : '${names.take(3).join(', ')} +${names.length - 3} more';
  }

  bool accepts(TeacherAssignment a) =>
      a.activityCode == first.activityCode &&
      a.levelNumber == first.levelNumber &&
      a.note == first.note &&
      a.fileUrl == first.fileUrl &&
      a.link == first.link &&
      a.dueDate == first.dueDate &&
      first.createdAt.difference(a.createdAt).abs() < const Duration(minutes: 1);

  static List<_AssignmentBatch> group(List<TeacherAssignment> all) {
    final out = <_AssignmentBatch>[];
    for (final a in all) {
      if (out.isNotEmpty && out.last.accepts(a)) {
        out.last.items.add(a);
      } else {
        out.add(_AssignmentBatch([a]));
      }
    }
    return out;
  }
}

class _Notification {
  final int id;

  /// The real notifications.id (uuid) in the database, used to mark it read.
  final String uuid;
  final String type;
  final String student;
  final String message;
  final String time;
  bool read;

  /// The full activity report of an "assignment completed" notification.
  final ActivityReportData? report;

  _Notification({
    required this.id,
    required this.uuid,
    required this.type,
    required this.student,
    required this.message,
    required this.time,
    required this.read,
    this.report,
  });
}

// ─── Main Widget ──────────────────────────────────────────────────────────────

class TeacherDashboardScreen extends StatefulWidget {
  final VoidCallback onLogout;

  const TeacherDashboardScreen({super.key, required this.onLogout});

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

typedef _DashboardView = String;

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen>
    with TickerProviderStateMixin {
  _DashboardView _activeView = 'overview';
  _DashboardView _previousView = 'overview';
  bool _showNavigationSidebar = false;
  bool _showCreateGroup = false;
  bool _showCreateAssignment = false;
  String? _showAIExplanation;
  bool _showMessageModal = false;
  bool _openingChat = false;
  // AFTER
  String? _selectedClass; // teacher_groups.id, null = all students
  String _rosterSearchQuery = '';
  int? _replyingToNotification;
  final _replyController = TextEditingController();
  bool _isRecording = false;
  int? _showBadgeModal;
  int _selectedStars = 0;
  final _badgeCommentController = TextEditingController();
  final Set<int> _badgeAssigned = {};
  bool _showLogoutConfirm = false;
  bool _showSidebar = false;

  // Student Details page (opened from the roster) and assignment details page.
  StudentSkills? _profileStudent;
  String _profileReturnView = 'roster';
  List<RecentActivity> _recent = [];
  bool _recentLoading = false;
  _AssignmentBatch? _openBatch;

  final List<_Student> _students = const [
    _Student(id: 1, name: 'Alex Johnson', age: 8, grade: 3, progress: 78, status: 'active', lastActive: 'Today, 2:30 PM', email: 'alex.parent@email.com', avatar: '👦', groupId: 1),
    _Student(id: 2, name: 'Sarah Williams', age: 10, grade: 5, progress: 85, status: 'excellent', lastActive: 'Today, 1:00 PM', email: 'sarah.parent@email.com', avatar: '👧', groupId: 2),
    _Student(id: 3, name: 'Michael Brown', age: 9, grade: 4, progress: 55, status: 'needs attention', lastActive: '3 days ago', email: 'michael.parent@email.com', avatar: '👦', groupId: 3),
    _Student(id: 4, name: 'Emma Davis', age: 7, grade: 2, progress: 90, status: 'excellent', lastActive: 'Today, 11:30 AM', email: 'emma.parent@email.com', avatar: '👧', groupId: 1),
    _Student(id: 5, name: 'James Wilson', age: 8, grade: 3, progress: 72, status: 'active', lastActive: 'Yesterday, 4:00 PM', email: 'james.parent@email.com', avatar: '👦', groupId: 2),
    _Student(id: 6, name: 'Olivia Martinez', age: 8, grade: 3, progress: 88, status: 'excellent', lastActive: 'Today, 10:15 AM', email: 'olivia.parent@email.com', avatar: '👧', groupId: 1),
    _Student(id: 7, name: 'Noah Anderson', age: 8, grade: 3, progress: 45, status: 'needs attention', lastActive: '2 days ago', email: 'noah.parent@email.com', avatar: '👦', groupId: 1),
    _Student(id: 8, name: 'Sophia Taylor', age: 8, grade: 3, progress: 92, status: 'excellent', lastActive: 'Today, 3:45 PM', email: 'sophia.parent@email.com', avatar: '👧', groupId: 1),
    _Student(id: 9, name: 'Liam Garcia', age: 8, grade: 3, progress: 68, status: 'active', lastActive: 'Today, 12:00 PM', email: 'liam.parent@email.com', avatar: '👦', groupId: 1),
    _Student(id: 10, name: 'Ava Rodriguez', age: 8, grade: 3, progress: 58, status: 'needs attention', lastActive: 'Yesterday, 2:00 PM', email: 'ava.parent@email.com', avatar: '👧', groupId: 1),
  ];

  // A getter so the colours follow the current theme.
 // AFTER
  // The teacher's real groups (loaded in _loadGroups).
  List<TeacherGroup> _teacherGroups = [];

  // A getter so the colours follow the current theme.
  List<_Group> get _groups => [
    for (final g in _teacherGroups)
      _Group(
        id: g.id,
        name: g.name,
       // AFTER
        studentCount: g.childIds.where((id) => _classSkills.any((s) => s.id == id)).length,
        avgProgress: 0,
        color: _groupColor(g.colorHex),
        emoji: '📘',
      ),
  ];

  List<_AssignmentBatch> _assignments = [];
  bool _assignmentsLoading = true;

  // Assignments tab filters
  bool _assignNewestFirst = true;
  String _assignScope = 'all'; // all | class | individual
  String? _assignStudentId; // null = all students
  List<StudentSkills> _classSkills = [];
  bool _classSkillsLoading = true;

  ClassAnalytics? _analytics;
  bool _analyticsLoading = true;

  List<_Notification> _notifications = [];
  bool _notifLoading = true;
// AFTER
  /// Child ids in the selected group, or null when "All Classes" is selected.
  Set<String>? get _selectedGroupIds {
    final id = _selectedClass;
    if (id == null) return null;
    for (final g in _teacherGroups) {
      if (g.id == id) return g.childIds;
    }
    return null;
  }

  /// Every real student, or only the selected group's students. All the
  /// dashboard tabs read this instead of _classSkills.
  List<StudentSkills> get _visibleSkills {
    final ids = _selectedGroupIds;
    if (ids == null) return _classSkills;
    return _classSkills.where((s) => ids.contains(s.id)).toList();
  }

  /// Average overall score of the visible students; null if nobody has played.
  int? get _visibleAverage {
    final v = [for (final s in _visibleSkills) if (s.overall != null) s.overall!];
    return v.isEmpty ? null : (v.reduce((a, b) => a + b) / v.length).round();
  }

  int get _visibleActiveToday {
    final now = DateTime.now();
    return _visibleSkills.where((s) {
      final t = s.lastActive?.toLocal();
      return t != null && t.year == now.year && t.month == now.month && t.day == now.day;
    }).length;
  }

  _Group? get _currentClass {
    final id = _selectedClass;
    if (id == null) return null;
    for (final g in _groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  void _handleViewChange(String view) {
    setState(() {
      if (view != 'messages') {
        _previousView = _activeView;
      } else {
        _previousView = _activeView == 'messages' ? _previousView : _activeView;
      }
      _activeView = view;
    });
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  void initState() {
    super.initState();
    ParentProfileService.load(); // fills name + photo notifiers
    _loadNotifications();
   // AFTER
    _loadAssignments();
    _loadClassSkills();
    _loadAnalytics();
    _loadGroups();
  }

  Future<void> _loadAnalytics() async {
    final ids = _selectedGroupIds;
    if (ids != null && ids.isEmpty) {
      // Empty group: nothing to ask the server about.
      setState(() {
        _analytics = const ClassAnalytics(totalStudents: 0);
        _analyticsLoading = false;
      });
      return;
    }
    final a = await TeacherAssignmentService.classAnalytics(childIds: ids);
    if (!mounted) return;
    // Ignore a late answer if the group changed while it was loading.
    if (ids?.length != _selectedGroupIds?.length) return;
    setState(() {
      _analytics = a;
      _analyticsLoading = false;
    });
  }

 // AFTER
  // ─── GROUPS ──────────────────────────────────────────────────────────────────

  Future<void> _loadGroups() async {
    final rows = await TeacherGroupService.mine();
    if (!mounted) return;
    final hadSelection = _selectedClass != null;
    setState(() {
      _teacherGroups = rows;
      if (_selectedClass != null && !rows.any((g) => g.id == _selectedClass)) {
        _selectedClass = null;
      }
      if (hadSelection) _analyticsLoading = true;
    });
    // Members may have changed, or the open group was deleted.
    if (hadSelection) _loadAnalytics();
  }

  Color _groupColor(String hex) =>
      ThemedColors.bg(Color(int.tryParse('FF$hex', radix: 16) ?? 0xFFA5B4FC));

  /// null = All Classes (every student).
  void _selectGroup(String? id) {
    setState(() {
      _selectedClass = id;
      _showSidebar = false;
      _assignScope = 'all';
      _assignStudentId = null;
      _analyticsLoading = true;
    });
    _loadAnalytics();
  }

  Future<void> _confirmDeleteGroup(TeacherGroup g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${g.name}"?'),
        content: const Text(
            'The students are not deleted, only this group. Assignments already sent stay as they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Color(0xFFEF4444))),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await TeacherGroupService.delete(g.id);
      if (!mounted) return;
      if (_selectedClass == g.id) setState(() => _selectedClass = null);
      _loadGroups();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Couldn't delete the group: ${e.toString().replaceFirst('Exception: ', '')}")));
    }
  }

  /// One sheet for both creating a group and managing an existing one
  /// (rename, add/remove students, delete).
  Future<void> _openGroupEditor({TeacherGroup? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final picked = Set<String>.of(existing?.childIds ?? const <String>{});
    String? error;
    var saving = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        Future<void> save() async {
          final name = nameCtrl.text.trim();
          if (name.isEmpty) {
            setSheet(() => error = 'Give the group a name.');
            return;
          }
          setSheet(() {
            saving = true;
            error = null;
          });
          try {
            if (existing == null) {
              await TeacherGroupService.create(name, picked,
                  existingCount: _teacherGroups.length);
            } else {
              await TeacherGroupService.save(existing, name, picked);
            }
            if (ctx.mounted) Navigator.pop(ctx, true);
          } catch (e) {
            setSheet(() {
              saving = false;
              error = e.toString().replaceFirst('Exception: ', '');
            });
          }
        }

        final students = _classSkills;
        final allPicked = students.isNotEmpty && picked.length == students.length;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      existing == null ? '👥 Create New Group' : '✏️ Edit Group',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Group name',
                        hintText: 'e.g., Grade 3 - Group B',
                        counterText: '',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Students (${picked.length} selected)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151))),
                          ),
                        ),
                        TextButton(
                          onPressed: students.isEmpty
                              ? null
                              : () => setSheet(() {
                                    if (allPicked) {
                                      picked.clear();
                                    } else {
                                      picked
                                        ..clear()
                                        ..addAll(students.map((s) => s.id));
                                    }
                                  }),
                          child: Text(allPicked ? 'Clear' : 'Select all'),
                        ),
                      ],
                    ),
                    Flexible(
                      child: students.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: Text('No students found.',
                                    style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              children: [
                                for (final s in students)
                                  CheckboxListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    controlAffinity: ListTileControlAffinity.leading,
                                    value: picked.contains(s.id),
                                    title: Text(s.name),
                                    subtitle: s.grade == null ? null : Text('Grade ${s.grade}'),
                                    onChanged: (on) => setSheet(() {
                                      if (on == true) {
                                        picked.add(s.id);
                                      } else {
                                        picked.remove(s.id);
                                      }
                                    }),
                                  ),
                              ],
                            ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error!, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFFB91C1C)))),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (existing != null)
                          TextButton(
                            onPressed: saving
                                ? null
                                : () {
                                    Navigator.pop(ctx, false);
                                    _confirmDeleteGroup(existing);
                                  },
                            child: const Text('Delete group', style: TextStyle(color: Color(0xFFEF4444))),
                          ),
                        const Spacer(),
                        TextButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: saving ? null : save,
                          child: Text(saving ? 'Saving…' : existing == null ? 'Create Group' : 'Save'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );

    // Dispose after the sheet's close animation has finished.
    Future.delayed(const Duration(milliseconds: 500), nameCtrl.dispose);
    if (saved == true) _loadGroups();
  }

  Future<void> _loadClassSkills() async {
    final rows = await TeacherAssignmentService.classSkills();
    if (!mounted) return;
    setState(() {
      _classSkills = rows;
      _classSkillsLoading = false;
    });
  }

  Future<void> _loadAssignments() async {
    final mine = await TeacherAssignmentService.mine();
    if (!mounted) return;
    setState(() {
      _assignments = _AssignmentBatch.group(mine);
      _assignmentsLoading = false;
      // Keep an open details page on the same batch after a reload.
      final open = _openBatch;
      if (open != null) {
        final ids = open.items.map((a) => a.id).toSet();
        _openBatch = _assignments.cast<_AssignmentBatch?>().firstWhere(
            (b) => b!.items.any((a) => ids.contains(a.id)),
            orElse: () => null);
        if (_openBatch == null && _activeView == 'assignment-details') {
          _activeView = 'assignments';
        }
      }
    });
  }

  /// Opens the create screen; on a successful assign it pops back here and
  /// the Assignments tab shows the new card.
  Future<void> _openCreateAssignment([List<String> childIds = const []]) async {
    final created = await Navigator.push<bool>(
      context,// AFTER
      MaterialPageRoute(
        builder: (_) => CreateAssignmentScreen(
          initialChildIds: childIds,
          initialGroupId: childIds.isEmpty ? _selectedClass : null,
          scopeGroupId: _selectedClass,
        ),
      ),
    );
    if (!mounted) return;
    if (created == true) {
      _resetAssignFilters();
      _handleViewChange('assignments');
    }
    _loadAssignments();
  }

  Future<void> _removeAssignment(TeacherAssignment a) async {
    try {
      await TeacherAssignmentService.delete(a.id);
      _loadAssignments();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Couldn't remove it: $e")));
    }
  }

  Future<void> _loadNotifications() async {
    try {
      final live = await NotificationService.fetchNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = live.asMap().entries.map((e) {
          final n = e.value;
          final childName = n.metadata['child_name'] as String? ?? 'A student';
          final assessType = n.metadata['assessment_type'] as String? ?? 'an assessment';
          final score = n.metadata['score'];
          if (n.type == AssignmentReportNotifier.type) {
            final report = ActivityReportData.tryFromJson(n.metadata['report']);
            final title = report?.assignment?.title ?? report?.activityName ?? 'an assignment';
            return _Notification(
              id: e.key + 1,
              uuid: n.id,
              type: n.type,
              student: childName,
              message: 'completed "$title" · ${n.body}',
              time: n.relativeTime,
              read: n.isRead,
              report: report,
            );
          }
          return _Notification(
            id: e.key + 1,
            uuid: n.id,
            type: n.type == 'assessment_complete' ? 'achievement' : n.type,
            student: childName,
            message: score != null
                ? 'completed $assessType with $score% score'
                : n.body,
            time: n.relativeTime,
            read: n.isRead,
          );
        }).toList();
        _notifLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _notifLoading = false);
    }
  }

  Future<void> _markAllNotificationsRead() async {
    if (_notifications.every((n) => n.read)) return;
    setState(() {
      for (final n in _notifications) {
        n.read = true;
      }
    });
    await NotificationService.markAllAsRead();
  }

  @override
  void dispose() {
    _replyController.dispose();
    _badgeCommentController.dispose();
    super.dispose();
  }

  // ─── BUILD ──────────────────────────────────────────────────────────────────

  Future<void> _handleSystemBack() async {
    // 1. Overlays, top-most first.
    if (_showLogoutConfirm) {
      setState(() => _showLogoutConfirm = false);
      return;
    }
    if (_showBadgeModal != null) {
      setState(() => _showBadgeModal = null);
      return;
    }
    if (_showMessageModal) {
      setState(() => _showMessageModal = false);
      return;
    }
    if (_showCreateGroup) {
      setState(() => _showCreateGroup = false);
      return;
    }
    if (_showAIExplanation != null) {
      setState(() => _showAIExplanation = null);
      return;
    }
    if (_showNavigationSidebar) {
      setState(() => _showNavigationSidebar = false);
      return;
    }
    if (_showSidebar) {
      setState(() => _showSidebar = false);
      return;
    }

    // 2. Views, matching each view's on-screen back button.
    switch (_activeView) {
      case 'overview':
        break;
      case 'student-profile':
        _handleViewChange(_profileReturnView);
        return;
      case 'assignment-details':
        _handleViewChange('assignments');
        return;
      case 'messages':
        // The Messages tab has its own back handling
        // (chat -> inbox -> previous view), so do nothing here.
        return;
      case 'assignment-history':
        _handleViewChange(
            _previousView == _activeView ? 'overview' : _previousView);
        return;
      default:
        _handleViewChange('overview');
        return;
    }

    // 3. Home view: ask before closing the app.
    final leave = await AppNav.confirm(
      context,
      title: 'Close Dyssist?',
      message: 'Do you want to close the app?',
      confirmLabel: 'Close app',
      cancelLabel: 'Stay',
    );
    if (leave && mounted) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final isMessages = _activeView == 'messages' || _activeView == 'assignment-history';

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF0F4F8)),
      body: Stack(
          children: [
      Column(
      children: [
      if (!isMessages) _buildHeader(),
    if (!isMessages) _buildTabs(),
        Expanded(
          child: _activeView == 'messages'
              ? TeacherMessagesTab(
            onBack: () => _handleViewChange(_previousView),
            childIds: _selectedGroupIds,
            groupName: _currentClass?.name,
          )
              : SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            child: _buildActiveView(),
          ),
        ),
    ],
    ),

          // Navigation Sidebar Overlay
          if (_showNavigationSidebar) _buildNavSidebarOverlay(),
          if (_showSidebar) _buildClassSidebarOverlay(),
          // Modals
          if (_showAIExplanation != null) _buildAIModal(),
          if (_showCreateGroup) _buildCreateGroupModal(),

          if (_showMessageModal) _buildMessageModal(),
          if (_showBadgeModal != null) _buildBadgeModal(),
          if (_showLogoutConfirm) _buildLogoutDialog(),
        ],
      ),
    );
  }

  Widget _buildActiveView() {
    switch (_activeView) {
      case 'overview': return _buildOverview();
      case 'students': return _buildStudents();
      case 'assignments': return _buildAssignments();
      case 'analytics': return _buildAnalytics();
      case 'notifications': return _buildNotifications();
      case 'roster': return _buildRoster();
      case 'student-profile': return _buildStudentProfile();
      case 'assignment-details': return _buildAssignmentDetails();
      default: return _buildOverview();
    }
  }

  // ─── HEADER ─────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final unread = _notifications.where((n) => !n.read).length;
    return Container(
      color: ThemedColors.bg(Colors.white),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _showNavigationSidebar = true),
                    child: Icon(Icons.menu, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 26),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ValueListenableBuilder<String>(
                      valueListenable: ParentProfileService.displayName,
                      builder: (_, name, __) => Text(
                        name.isEmpty ? '${_greeting()}!' : '${_greeting()}, $name!',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333))),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _currentClass != null
                        ? RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(text: _currentClass!.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: ThemedColors.fg(const Color(0xFF333333)))),// AFTER
                          TextSpan(text: ' • ${_visibleSkills.length} students', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    )
                        : Text('${_classSkills.length} students', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ),
                  // Notifications button
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GestureDetector(
                        onTap: () => _handleViewChange('notifications'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Icon(Icons.notifications_outlined, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 26),
                        ),
                      ),
                      if (unread > 0)
                        Positioned(
                          top: -4,
                          right: 0,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEF4444)), shape: BoxShape.circle, border: Border.all(color: ThemedColors.line(Colors.white), width: 2)),
                            child: Center(child: Text('$unread', style: TextStyle(fontSize: 9, color: ThemedColors.fg(Colors.white), fontWeight: FontWeight.w700))),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => setState(() => _showLogoutConfirm = true),
                    child: ValueListenableBuilder<String?>(
                      valueListenable: ParentProfileService.avatarUrl,
                      builder: (_, url, __) => Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(const Color(0xFFC7D2FE)),
                          shape: BoxShape.circle,
                          border: Border.all(color: ThemedColors.line(const Color(0xFF6366F1)), width: 2.5),
                          image: url != null
                              ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
                              : null,
                        ),
                        child: url != null
                            ? null
                            : Center(
                          child: ValueListenableBuilder<String>(
                            valueListenable: ParentProfileService.displayName,
                            builder: (_, n, __) => Text(
                              n.isEmpty ? '?' : initialsOf(n),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF4338CA))),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── TABS ────────────────────────────────────────────────────────────────────

  Widget _buildTabs() {
    final tabs = [
      {'id': 'overview', 'label': 'Overview', 'icon': Icons.home_outlined},
      {'id': 'students', 'label': 'Students', 'icon': Icons.people_outline},
      {'id': 'assignments', 'label': 'Assignments', 'icon': Icons.menu_book_outlined},
      {'id': 'analytics', 'label': 'Analytics', 'icon': Icons.bar_chart},
      {'id': 'messages', 'label': 'Messages', 'icon': Icons.chat_bubble_outline},
    ];

    return Container(
      color: ThemedColors.bg(Colors.white),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: tabs.map((tab) {
                final isActive = _activeView == tab['id'];
                return GestureDetector(
                  onTap: () {
                    if (tab['id'] == 'assignments' && _activeView != 'assignments') {
                      _resetAssignFilters();
                    }
                    _handleViewChange(tab['id'] as String);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(tab['icon'] as IconData, size: 16, color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF6B7280))),
                            const SizedBox(width: 6),
                            Text(
                              tab['label'] as String,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                                color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF6B7280)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        if (isActive)
                          Container(height: 3, width: 60, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF6366F1)), borderRadius: BorderRadius.circular(4))),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
        ],
      ),
    );
  }

  // ─── OVERVIEW ───────────────────────────────────────────────────────────────

  Widget _buildOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Stats Row
        Row(
          children: [// AFTER
            _buildStatCard('Total Students', '${_visibleSkills.length}', _currentClass?.name ?? 'Registered', '👥', ThemedColors.bg(const Color(0xFFE0E7FF)), ThemedColors.bg(const Color(0xFFC7D2FE))),
            const SizedBox(width: 8),
            _buildStatCard('Class Average', _visibleAverage == null ? '–' : '$_visibleAverage%', '${_visibleSkills.where((s) => s.overall != null).length} students scored', '📈', ThemedColors.bg(const Color(0xFFFCE7F3)), ThemedColors.bg(const Color(0xFFFBCFE8))),
            const SizedBox(width: 8),
            _buildStatCard('Active Today', '$_visibleActiveToday', 'Played today', '🔥', ThemedColors.bg(const Color(0xFFDBEAFE)), ThemedColors.bg(const Color(0xFFBFDBFE))),
          ],
        ),
        const SizedBox(height: 16),

        // Skill Spread Card
        _buildSkillSpreadCard(),
        const SizedBox(height: 16),

        // Alerts Card
        _buildAlertsCard(),
        const SizedBox(height: 16),

        // Quick Actions
        _buildQuickActionsCard(),
        const SizedBox(height: 16),

        // AI Tip
        _buildAITipCard(),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, String subtitle, String emoji, Color bg, Color border) {
    return Expanded(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 400),
        builder: (context, v, child) => Opacity(opacity: v, child: child),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(height: 4),
              Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              Text(subtitle, style: TextStyle(fontSize: 9, color: ThemedColors.fg(const Color(0xFF9CA3AF))), overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkillSpreadCard() {
    // One dot per child who has played a game in that subject.
    const subjects = StudentSkills.subjects;
    final scores = [
      for (final subject in subjects)
        [// AFTER
          for (final s in _visibleSkills)
            if (s.skills[subject] != null) (name: s.name, score: s.skills[subject]!),
        ],
    ];
    final hasAny = scores.any((row) => row.isNotEmpty);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0xFFA5B4FC)).withOpacity(0.15), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFC7D2FE)), width: 3)),
                child: Icon(Icons.bar_chart, color: ThemedColors.fg(const Color(0xFF6366F1)), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Class Skill Spread', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('Individual student positioning', style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => _showAIExplanation = 'performance'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFC7D2FE)), width: 3)),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome, size: 14, color: ThemedColors.fg(const Color(0xFF4338CA))),
                      const SizedBox(width: 4),
                      Text('AI Explain', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_classSkillsLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!hasAny)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text('No games played yet. Scores appear here once students play.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ),
            )
          else ...[
          // Mastery zone label
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFD1FAE5)), borderRadius: BorderRadius.circular(20)),
              child: Text('MASTERY ZONE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF065F46)), letterSpacing: 0.5)),
            ),
          ),
          const SizedBox(height: 12),
          // Dot plots
          ...List.generate(subjects.length, (idx) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(subjects[idx], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF374151)))),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 32,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            // Track line
                            Positioned(top: 15, left: 0, right: 0, child: Container(height: 2, color: ThemedColors.bg(const Color(0xFFE5E7EB)))),
                            // Mastery zone
                            Positioned(
                              top: 0, bottom: 0,
                              left: w * 0.75, right: 0,
                              child: Container(decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFD1FAE5)).withOpacity(0.4), borderRadius: BorderRadius.circular(8))),
                            ),
                            // Dots
                            ...scores[idx].map((dot) {
                              final score = dot.score.clamp(0, 100);
                              final isStruggling = score < 60;
                              return Positioned(
                                left: (w * score / 100 - 6).clamp(0.0, w - 12),
                                top: 10,
                                child: Tooltip(
                                  message: '${dot.name}: $score%',
                                  child: Container(
                                    width: 12, height: 12,
                                    decoration: BoxDecoration(
                                      color: isStruggling ? ThemedColors.bg(const Color(0xFFFB923C)) : ThemedColors.bg(const Color(0xFF8B5CF6)),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: ThemedColors.line(Colors.white), width: 2),
                                      boxShadow: [BoxShadow(color: (isStruggling ? ThemedColors.bg(const Color(0xFFFB923C)) : ThemedColors.bg(const Color(0xFF8B5CF6))).withOpacity(0.4), blurRadius: 6)],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }),
          // Legend
          Divider(color: ThemedColors.line(const Color(0xFFF3F4F6))),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 24,
            runSpacing: 8,
            children: [
              _buildDotLegend(ThemedColors.bg(const Color(0xFF8B5CF6)), 'On Track (60%+)'),
              _buildDotLegend(ThemedColors.bg(const Color(0xFFFB923C)), 'Needs Attention (<60%)'),
            ],
          ),
          ],
          const SizedBox(height: 12),
          Center(
            child: GestureDetector(
              onTap: () => _handleViewChange('roster'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                ),
                child: Text('View Student Details →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4B5563)))),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDotLegend(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
      ],
    );
  }

  Widget _buildAlertsCard() {
    final unread = _notifications.where((n) => !n.read).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFEF3C7)), width: 3),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0xFFFEF3C7)).withOpacity(0.3), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEF3C7)), borderRadius: BorderRadius.circular(10), border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 3)),
                child: Icon(Icons.notifications_outlined, color: ThemedColors.fg(const Color(0xFFD97706)), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Alerts 🔔', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('New notifications', style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFCA5A5)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFFEE2E2)), width: 3)),
                child: Text('${unread.length} NEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF7F1D1D)))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._notifications.take(3).map((n) => _buildNotificationItem(n)),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => _handleViewChange('notifications'),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFFDE68A)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ThemedColors.line(const Color(0xFFFCD34D)), width: 3),
              ),
              child: Center(child: Text('View All Notifications →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF92400E))))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem(_Notification n) {
    final emoji = n.type == 'achievement'
        ? '🏆'
        : n.type == 'alert'
            ? '⚠️'
            : n.type == AssignmentReportNotifier.type
                ? '📋'
                : '💬';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: n.read ? ThemedColors.bg(const Color(0xFFF9FAFB)) : ThemedColors.bg(const Color(0xFFFEF3C7)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: n.read ? ThemedColors.line(const Color(0xFFF3F4F6)) : ThemedColors.line(const Color(0xFFFDE68A)), width: 3),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Text.rich (not RichText) so the chosen font and text size apply.
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF333333)), fontWeight: FontWeight.w600),
                    children: [
                      TextSpan(text: n.student, style: const TextStyle(fontWeight: FontWeight.w800)),
                      TextSpan(text: ' ${n.message}'),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(n.time, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                if (n.report != null) ...[
                  const SizedBox(height: 8),
                  ReportActions(report: n.report!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFE0E7FF)),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ThemedColors.line(const Color(0xFFC7D2FE)), width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('⚡ Quick Actions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
          const SizedBox(height: 12),
          _buildActionButton('👥', 'New Group', ThemedColors.bg(Colors.white), ThemedColors.bg(const Color(0xFF4338CA)), ThemedColors.bg(const Color(0xFFC7D2FE)), () => _openGroupEditor()),
          const SizedBox(height: 8),
          _buildActionButton('📝', 'New Assignment', ThemedColors.bg(const Color(0xFFC7D2FE)), ThemedColors.bg(const Color(0xFF312E81)), ThemedColors.bg(const Color(0xFFA5B4FC)), _openCreateAssignment),
        ],
      ),
    );
  }

  Widget _buildActionButton(String emoji, String label, Color bg, Color textColor, Color border, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border, width: 3)),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textColor))),
          ],
        ),
      ),
    );
  }

  Widget _buildAITipCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFFEF3C7)),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(10), border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 3)),
                child: const Center(child: Text('🤖', style: TextStyle(fontSize: 20))),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('AI Smart Tip of the Day', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF78350F))))),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Your class shows 23% better engagement during morning sessions (9-11 AM). Try scheduling complex activities during this golden hour! ⏰',
            style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF92400E)), height: 1.5),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => setState(() => _showAIExplanation = 'ai-insight'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 3)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Learn More', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFFD97706)))),
                  const SizedBox(width: 4),
                  Icon(Icons.bolt, size: 14, color: ThemedColors.fg(const Color(0xFFD97706))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── STUDENTS ────────────────────────────────────────────────────────────────

  Widget _buildStudents() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('👥 Students', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 4),// AFTER
        Text('${_visibleSkills.length} students', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        const SizedBox(height: 16),
        if (_classSkillsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_visibleSkills.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text(
              _selectedClass == null
                  ? 'No students found.'
                  : 'No students in this group yet. Tap ⋯ next to the group in the menu to add some.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
            )),
          )
        else
          ..._visibleSkills.map((s) => _buildStudentListItem(s)),
      ],
    );
  }

  Widget _buildStudentListItem(StudentSkills student) {
    final overall = student.overall;
    final needsAttention = overall != null && overall < 60;
    return GestureDetector(
      onTap: () => _openStudentProfile(student),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThemedColors.line(const Color(0xFFF3F4F6)), width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), shape: BoxShape.circle),
              child: Center(
                child: Text(student.name.isEmpty ? '?' : student.name[0].toUpperCase(),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(student.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text(
                    [
                      if (student.age != null) 'Age ${student.age}',
                      student.gamesPlayed == 0
                          ? 'No games played yet'
                          : '${student.gamesPlayed} ${student.gamesPlayed == 1 ? 'game' : 'games'} played',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: overall == null
                    ? ThemedColors.bg(const Color(0xFFD1D5DB))
                    : needsAttention ? ThemedColors.bg(const Color(0xFFFCA5A5)) : ThemedColors.bg(const Color(0xFFA5B4FC)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(overall == null ? '–' : '$overall%',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  // ─── ASSIGNMENTS ─────────────────────────────────────────────────────────────

  /// True when this assignment went to every student in the teacher's class.
  /// (A class with fewer than 2 students has no "whole class" assignments.)
  bool _isWholeClass(_AssignmentBatch b) {
    // With a group open, "whole" means every student in that group.
    final inGroup = _selectedClass != null;
    final classIds = _visibleSkills.map((s) => s.id).toSet();
    if (classIds.length < (inGroup ? 1 : 2)) return false;
    final ids = b.items.map((a) => a.childId).toSet();
    return ids.containsAll(classIds);
  }

  bool get _hasActiveAssignFilter =>
      _assignScope != 'all' || _assignStudentId != null || !_assignNewestFirst;

  void _resetAssignFilters() {
    setState(() {
      _assignNewestFirst = true;
      _assignScope = 'all';
      _assignStudentId = null;
    });
  }

  /// Used by "View All Assignments" on the Student Details page.
  void _openAssignmentsFor(StudentSkills s) {
    setState(() {
      _assignScope = 'individual';
      _assignStudentId = s.id;
    });
    _handleViewChange('assignments');
  }

  List<_AssignmentBatch> get _visibleAssignments {
    final out = <_AssignmentBatch>[];
   // AFTER
    final groupIds = _selectedGroupIds;
    for (final b in _assignments) {
      // With a group open, only show assignments that went to its students.
      if (groupIds != null && !b.items.any((a) => groupIds.contains(a.childId))) continue;
      final whole = _isWholeClass(b);
      if (_assignScope == 'class' && !whole) continue;
      if (_assignScope == 'individual' && _assignStudentId == null && whole) continue;

      final sid = _assignScope == 'class' ? null : _assignStudentId;
      if (sid == null) {
        out.add(b);
        continue;
      }
      // Keep the whole assignment (all recipients) if this student is one of them.
      if (b.items.any((a) => a.childId == sid)) out.add(b);
    }
    out.sort((a, b) => _assignNewestFirst
        ? b.first.createdAt.compareTo(a.first.createdAt)
        : a.first.createdAt.compareTo(b.first.createdAt));
    return out;
  }

  void _openAssignFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ThemedColors.bg(Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        Widget pill(String label, bool selected, VoidCallback onTap) {
          return GestureDetector(
            onTap: () {
              onTap();
              setSheet(() {});
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? ThemedColors.bg(const Color(0xFF6366F1))
                    : ThemedColors.bg(const Color(0xFFF3F4F6)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? ThemedColors.bg(const Color(0xFF6366F1))
                      : ThemedColors.line(const Color(0xFFE5E7EB)),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? ThemedColors.fg(Colors.white)
                      : ThemedColors.fg(const Color(0xFF4B5563)),
                ),
              ),
            ),
          );
        }

        Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 8, top: 16),
          child: Text(t,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF6B7280)))),
        );

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filter assignments',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
                label('Sort by date'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  pill('Newest first', _assignNewestFirst,
                          () => setState(() => _assignNewestFirst = true)),
                  pill('Oldest first', !_assignNewestFirst,
                          () => setState(() => _assignNewestFirst = false)),
                ]),
                label('Show assignments for'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  pill(_currentClass?.name ?? 'Whole class', _assignScope == 'class', () {
                    setState(() {
                      _assignScope = _assignScope == 'class' ? 'all' : 'class';
                      _assignStudentId = null;
                    });
                  }),
                  pill('Individual students', _assignScope == 'individual', () {
                    setState(() {
                      _assignScope = _assignScope == 'individual' ? 'all' : 'individual';
                      _assignStudentId = null;
                    });
                  }),
                ]),
                if (_assignScope == 'individual') ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        isExpanded: true,
                        // AFTER
                        value: _visibleSkills.any((s) => s.id == _assignStudentId) ? _assignStudentId : null,
                        dropdownColor: ThemedColors.bg(Colors.white),
                        icon: Icon(Icons.keyboard_arrow_down, color: ThemedColors.fg(const Color(0xFF6B7280))),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All students',
                                style: TextStyle(color: ThemedColors.fg(const Color(0xFF333333)))),
                          ),
                      // AFTER
                          for (final s in _visibleSkills)
                            DropdownMenuItem<String?>(
                              value: s.id,
                              child: Text(s.name,
                                  style: TextStyle(color: ThemedColors.fg(const Color(0xFF333333)))),
                            ),
                        ],
                        onChanged: (v) {
                          setState(() => _assignStudentId = v);
                          setSheet(() {});
                        },
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          _resetAssignFilters();
                          setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                          ),
                          child: Center(
                            child: Text('Reset',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(ctx).pop(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFF6366F1)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text('Done',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: ThemedColors.fg(Colors.white))),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildAssignments() {
    final visible = _visibleAssignments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Assignments', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text('Manage and track learning activities', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
            GestureDetector(
              onTap: _openAssignFilterSheet,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                    ),
                    child: Icon(Icons.filter_list, size: 20, color: ThemedColors.fg(const Color(0xFF4338CA))),
                  ),
                  if (_hasActiveAssignFilter)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEF4444)), shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _openCreateAssignment,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF6366F1)), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    Icon(Icons.add, color: ThemedColors.fg(Colors.white), size: 18),
                    const SizedBox(width: 6),
                    Text('New', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white))),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_assignmentsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_assignments.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
            ),
            child: Text('Nothing assigned yet. Tap "New" to set a game for your students.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          )
        else if (visible.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
              ),
              child: Column(
                children: [
                  Text('No assignments match this filter.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _resetAssignFilters,
                    child: Text('Clear filters',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: ThemedColors.fg(const Color(0xFF4338CA)))),
                  ),
                ],
              ),
            )
          else
            ...visible.map((a) => _buildAssignmentCard(a)),
      ],
    );
  }

  Widget _buildAssignmentCard(_AssignmentBatch batch) {
    final a = batch.first;
    const looks = [
      (Icons.auto_awesome, [Color(0xFFFF6B6B), Color(0xFFFF8E53)]),
      (Icons.track_changes, [Color(0xFF10B981), Color(0xFF34D399)]),
      (Icons.bolt, [Color(0xFF8B5CF6), Color(0xFFA78BFA)]),
    ];
    final lookIdx = _assignments.indexWhere((b) => b.items.any((x) => x.id == batch.first.id));
    final look = looks[(lookIdx < 0 ? 0 : lookIdx) % looks.length];
    final pct = (batch.completed / batch.total * 100).round();
    final isCompleted = batch.isCompleted;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
        boxShadow: [BoxShadow(color: ThemedColors.bg(Colors.black).withValues(alpha:0.04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: look.$2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(look.$1, color: ThemedColors.fg(Colors.white), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.displayTitle, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                    if (a.title != null)
                      Text(a.activityLabel, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    if (a.note != null)
                      Text('"${a.note}"', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isCompleted ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFE0E7FF)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(isCompleted ? 'Completed' : 'Active',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isCompleted ? ThemedColors.fg(const Color(0xFF047857)) : ThemedColors.fg(const Color(0xFF4338CA)))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.people_outline, size: 14, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                  const SizedBox(width: 4),
                  Flexible(child: Text(_isWholeClass(batch) ? (_currentClass?.name ?? 'Whole class') : batch.students, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))))),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today_outlined, size: 14, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                  const SizedBox(width: 4),
                  Text(
                    a.dueDate == null
                        ? 'Assigned ${DateFormat('MMM d, yyyy').format(a.createdAt.toLocal())}'
                        : 'Due: ${DateFormat('MMM d, yyyy').format(a.dueDate!)}',
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: batch.completed / batch.total,
              backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
              valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF6366F1))),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 4),
          Text('$pct% Complete (${batch.completed}/${batch.total})',
              style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)), fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => _openAssignment(batch),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('View Details', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                  const SizedBox(width: 4),
                  Icon(Icons.open_in_new, size: 14, color: ThemedColors.fg(const Color(0xFF4338CA))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openAssignment(_AssignmentBatch batch) {
    final full = _assignments.firstWhere(
          (b) => b.items.any((a) => a.id == batch.first.id),
      orElse: () => batch,
    );
    setState(() => _openBatch = full);
    _handleViewChange('assignment-details');
  }

  /// One assignment: who has turned it in, who hasn't, and a remove button
  /// per student.
  Widget _buildAssignmentDetails() {
    final batch = _openBatch;
    if (batch == null) return const SizedBox();
    final a = batch.first;
    final missing = batch.total - batch.completed;
    final pct = (batch.completed / batch.total * 100).round();
    final due = a.dueDate == null
        ? 'Assigned ${DateFormat('MMM d, yyyy').format(a.createdAt.toLocal())}'
        : 'Due ${DateFormat('MMM d, yyyy').format(a.dueDate!)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: () => _handleViewChange('assignments'),
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                ),
                child: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 22),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.displayTitle, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 2),
                  Text(
                    [if (a.title != null) a.activityLabel, due].join(' · '),
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
        const SizedBox(height: 16),
        Row(
          children: [
            _detailStatTile(Icons.check_circle, '${batch.completed}', 'Turned In',
                ThemedColors.bg(const Color(0xFFD1FAE5)), ThemedColors.bg(const Color(0xFFA7F3D0)), ThemedColors.bg(const Color(0xFF059669)), ThemedColors.bg(const Color(0xFF065F46))),
            const SizedBox(width: 10),
            _detailStatTile(Icons.error, '$missing', 'Missing',
                ThemedColors.bg(const Color(0xFFFEE2E2)), ThemedColors.bg(const Color(0xFFFCA5A5)), ThemedColors.bg(const Color(0xFFDC2626)), ThemedColors.bg(const Color(0xFF991B1B))),
            const SizedBox(width: 10),
            _detailStatTile(Icons.emoji_events, '${batch.total}', 'Assigned',
                ThemedColors.bg(const Color(0xFFE0E7FF)), ThemedColors.bg(const Color(0xFFC7D2FE)), ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF4338CA))),
          ],
        ),
        const SizedBox(height: 16),
        // Completion progress
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Text('Completion Progress', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
                  Text('$pct%', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF6366F1)))),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: batch.completed / batch.total,
                  minHeight: 12,
                  backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                  valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF6366F1))),
                ),
              ),
            ],
          ),
        ),
        if (a.note != null || a.link != null || a.points != null || a.fileUrl != null) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a.note != null) ...[
                  Text('Instructions', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 4),
                  Text(a.note!, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF333333)), height: 1.4)),
                  const SizedBox(height: 10),
                ],
                if (a.link != null) ...[
                  Text('🔗 Link', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 4),
                  SelectableText(a.link!, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                  const SizedBox(height: 10),
                ],
                if (a.fileUrl != null) ...[
                  Text('📄 ${a.fileName ?? 'File'}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 4),
                  SelectableText(a.fileUrl!, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                  const SizedBox(height: 10),
                ],
                if (a.points != null)
                  Text('🏆 ${a.points} points', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        // Student roster
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Student Roster (${batch.total})', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 14),
              for (final item in batch.items) _buildRosterSubmission(item),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailStatTile(IconData icon, String value, String label, Color bg, Color border, Color iconColor, Color text) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: border, width: 3)),
        child: Column(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: text)),
            Text(label, style: TextStyle(fontSize: 12, color: text)),
          ],
        ),
      ),
    );
  }

  Future<void> _openSubmission(String url) async {
    final uri = Uri.tryParse(url);
    final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open the submission.")),
      );
    }
  }

  // Lower-case file extension of a submission, from its name or its URL.
  String _submissionExt(TeacherAssignment a) {
    String ext(String s) {
      final clean = s.split('?').first.toLowerCase();
      final i = clean.lastIndexOf('.');
      return i == -1 ? '' : clean.substring(i + 1);
    }

    final fromName = ext(a.submissionName ?? '');
    return fromName.isNotEmpty ? fromName : ext(a.submissionUrl ?? '');
  }

  bool _isImageSubmission(TeacherAssignment a) =>
      const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(_submissionExt(a));

  IconData _submissionIcon(String ext) {
    switch (ext) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'doc':
      case 'docx':
      case 'txt':
        return Icons.description_outlined;
      case 'mp3':
      case 'm4a':
      case 'wav':
      case 'aac':
        return Icons.audiotrack_outlined;
      case 'mp4':
      case 'mov':
        return Icons.videocam_outlined;
      default:
        return Icons.insert_drive_file_outlined;
    }
  }

  // Full-screen, pinch-to-zoom preview of an image submission.
  void _viewSubmissionImage(TeacherAssignment a) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: Colors.black,
        shape: const RoundedRectangleBorder(),
        child: SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: Image.network(
                      a.submissionUrl!,
                      fit: BoxFit.contain,
                      loadingBuilder: (c, child, p) => p == null
                          ? child
                          : const Center(child: CircularProgressIndicator(color: Colors.white)),
                      errorBuilder: (c, e, s) => const Center(
                        child: Text("Couldn't load this image",
                            style: TextStyle(color: Colors.white70)),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${a.childName ?? 'Student'} · ${a.submissionName ?? 'Submission'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open in another app',
                        icon: const Icon(Icons.open_in_new, color: Colors.white),
                        onPressed: () => _openSubmission(a.submissionUrl!),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // The "what the student handed in" block inside a roster card.
  Widget _buildSubmissionAttachment(TeacherAssignment a) {
    final ext = _submissionExt(a);
    final isImage = _isImageSubmission(a);
    final name = a.submissionName ?? 'Submission';
    final indigo = ThemedColors.bg(const Color(0xFF4338CA));

    Widget fileTile() => Row(
      children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFE0E7FF)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_submissionIcon(ext), color: indigo, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              if (ext.isNotEmpty)
                Text(ext.toUpperCase(),
                    style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
            ],
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Submitted work',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        const SizedBox(height: 8),
        if (isImage)
          GestureDetector(
            onTap: () => _viewSubmissionImage(a),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                color: ThemedColors.bg(const Color(0xFFF3F4F6)),
                child: Image.network(
                  a.submissionUrl!,
                  fit: BoxFit.cover,
                  height: 180,
                  width: double.infinity,
                  loadingBuilder: (c, child, p) => p == null
                      ? child
                      : const SizedBox(height: 180, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
                  errorBuilder: (c, e, s) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: fileTile(),
                  ),
                ),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 1.5),
            ),
            child: fileTile(),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            if (isImage)
              Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              )
            else
              const Spacer(),
            const SizedBox(width: 8),
            if (isImage)
              TextButton.icon(
                onPressed: () => _viewSubmissionImage(a),
                icon: const Icon(Icons.zoom_in, size: 18),
                label: const Text('View'),
                style: TextButton.styleFrom(foregroundColor: indigo),
              ),
            TextButton.icon(
              onPressed: () => _openSubmission(a.submissionUrl!),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Open'),
              style: TextButton.styleFrom(foregroundColor: indigo),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRosterSubmission(TeacherAssignment a) {
    final done = a.isDone;
    final hasWork = a.submissionUrl != null && a.submissionUrl!.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThemedColors.bg(const Color(0xFFF9FAFB)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: avatar, name + status, remove
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: done ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFFEE2E2)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: done ? ThemedColors.line(const Color(0xFFA7F3D0)) : ThemedColors.line(const Color(0xFFFCA5A5)), width: 2),
                ),
                child: Center(child: Text(done ? '😊' : '😟', style: const TextStyle(fontSize: 20))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.childName ?? 'Student',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: done ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFFEE2E2)),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: done ? ThemedColors.line(const Color(0xFFA7F3D0)) : ThemedColors.line(const Color(0xFFFCA5A5))),
                          ),
                          child: Text(done ? '✓ Turned In' : 'Missing',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: done ? ThemedColors.fg(const Color(0xFF065F46)) : ThemedColors.fg(const Color(0xFF991B1B)))),
                        ),
                        if (a.submittedAt != null)
                          Text(DateFormat('MMM d, h:mm a').format(a.submittedAt!.toLocal()),
                              style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                onPressed: () => _removeAssignment(a),
              ),
            ],
          ),
          // Body: what they handed in
          if (hasWork) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
            const SizedBox(height: 12),
            _buildSubmissionAttachment(a),
          ] else if (!done && a.requiresSubmission) ...[
            const SizedBox(height: 10),
            Text('Nothing uploaded yet',
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
          ],
        ],
      ),
    );
  }

  // ─── ANALYTICS ───────────────────────────────────────────────────────────────

  Widget _buildAnalytics() {
    // AFTER
    final base = _analytics;
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
   // AFTER
    // Student counts, average and active students are worked out from the
    // linked students shown here. Completion, time and weekly trends still
    // come from the server.
    final a = base == null
        ? null
        : ClassAnalytics(
            totalStudents: _visibleSkills.length,
            classAverage: _visibleAverage,
            scoredStudents: _visibleSkills.where((s) => s.overall != null).length,
            gamesStarted: base.gamesStarted,
            gamesFinished: base.gamesFinished,
            completionRate: base.completionRate,
            activeThisWeek: _visibleSkills
                .where((s) => s.lastActive != null && s.lastActive!.isAfter(weekAgo))
                .length,
            minutesThisWeek: base.minutesThisWeek,
            weekly: base.weekly,
          );
    String pct(int? v) => v == null ? '–' : '$v%';
    final mins = a?.minutesThisWeek ?? 0;
    final stats = [
      {'label': 'Class Average', 'value': pct(a?.classAverage),
       'trend': a == null ? '' : 'across ${a.scoredStudents} of ${a.totalStudents} students',
       'bg': ThemedColors.bg(const Color(0xFFD1FAE5)), 'border': ThemedColors.bg(const Color(0xFFBBF7D0)), 'emoji': '📈'},
      {'label': 'Completion Rate', 'value': pct(a?.completionRate),
       'trend': a == null ? '' : '${a.gamesFinished} of ${a.gamesStarted} games finished',
       'bg': ThemedColors.bg(const Color(0xFFE0E7FF)), 'border': ThemedColors.bg(const Color(0xFFC7D2FE)), 'emoji': '✅'},
      {'label': 'Active Students', 'value': a == null ? '–' : '${a.activeThisWeek}/${a.totalStudents}',
       'trend': 'This week', 'bg': ThemedColors.bg(const Color(0xFFFEF3C7)), 'border': ThemedColors.bg(const Color(0xFFFDE68A)), 'emoji': '🔥'},
      {'label': 'Time Invested', 'value': a == null ? '–' : mins >= 60 ? '${mins ~/ 60}h ${mins % 60}m' : '${mins}m',
       'trend': 'This week', 'bg': ThemedColors.bg(const Color(0xFFFCE7F3)), 'border': ThemedColors.bg(const Color(0xFFFBCFE8)), 'emoji': '⏰'},
    ];

    // Last 4 weeks, oldest first; a subject with no games that week has no bar.
    final weeklyData = [
      for (var i = 0; i < (a?.weekly.length ?? 0); i++)
        {'week': i == a!.weekly.length - 1 ? 'This wk' : 'Wk${i + 1}', ...a.weekly[i]},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('📊 Class Analytics', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
     // AFTER
       // AFTER
        Text(
          _selectedClass == null
              ? 'Numbers for all your linked students.'
              : 'Numbers for this group only.',
          style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
        ),
        const SizedBox(height: 16),
        if (_analyticsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
        // 2x2 grid
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.4,
          children: stats.map((s) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: s['bg'] as Color,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: s['border'] as Color, width: 3),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s['emoji'] as String, style: const TextStyle(fontSize: 20)),
                const SizedBox(height: 4),
                Text(s['label'] as String, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                Text(s['value'] as String, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(s['trend'] as String,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          )).toList(),
        ),
        const SizedBox(height: 16),
        // Weekly trend chart (custom bars)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('📈 Weekly Performance Trend', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
              Text('4-week progress across all learning areas', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              const SizedBox(height: 20),
              SizedBox(
                height: 180,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: weeklyData.map((week) {
                    final subjects = [
                      {'key': 'Phonics', 'color': ThemedColors.bg(const Color(0xFF8B5CF6))},
                      {'key': 'Reading', 'color': ThemedColors.bg(const Color(0xFF10B981))},
                      {'key': 'Spelling', 'color': ThemedColors.bg(const Color(0xFFF59E0B))},
                      {'key': 'Writing', 'color': ThemedColors.bg(const Color(0xFFEF4444))},
                    ];
                    return Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: subjects.map((s) {
                              final score = week[s['key'] as String] as int?;
                              final val = (score ?? 0) / 100;
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1),
                                child: Tooltip(
                                  message: score == null ? '${s['key']}: not played' : '${s['key']}: $score%',
                                  child: Container(
                                    width: 10,
                                    height: 160 * val,
                                    decoration: BoxDecoration(
                                      color: s['color'] as Color,
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 6),
                          Text(week['week'] as String, style: TextStyle(fontSize: 10, color: ThemedColors.fg(const Color(0xFF9CA3AF)), fontWeight: FontWeight.w600)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _buildDotLegend(ThemedColors.bg(const Color(0xFF8B5CF6)), 'Phonics'),
                  _buildDotLegend(ThemedColors.bg(const Color(0xFF10B981)), 'Reading'),
                  _buildDotLegend(ThemedColors.bg(const Color(0xFFF59E0B)), 'Spelling'),
                  _buildDotLegend(ThemedColors.bg(const Color(0xFFEF4444)), 'Writing'),
                ],
              ),
            ],
          ),
        ),
        ],
        const SizedBox(height: 16),
        // Quick-access roster
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('👥 Quick-Access Roster', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
             // AFTER
              Text('${_visibleSkills.length} students', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              const SizedBox(height: 12),
              ..._visibleSkills.map((s) => GestureDetector(
                onTap: () => _openStudentProfile(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFF3F4F6))))),
                  child: Row(
                    children: [
                      Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), shape: BoxShape.circle),
                        child: Center(
                          child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))))),
                      Text(s.overall == null ? 'No games yet' : '${s.overall}%',
                          style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      const SizedBox(width: 8),
                      Icon(Icons.chevron_right, color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 20),
                    ],
                  ),
                ),
              )),
            ],
          ),
        ),
      ],
    );
  }

  // ─── NOTIFICATIONS ───────────────────────────────────────────────────────────

  Widget _buildNotifications() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('🔔 Notifications', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text('Stay updated on student activities', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
            if (_notifications.any((n) => !n.read)) ...[
              GestureDetector(
                onTap: _markAllNotificationsRead,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFD1FAE5)), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.done_all, color: ThemedColors.fg(const Color(0xFF065F46)), size: 16),
                      const SizedBox(width: 4),
                      Text('Mark all read', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF065F46)))),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            GestureDetector(
              onTap: _loadNotifications,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.refresh, color: ThemedColors.fg(const Color(0xFF4338CA)), size: 20),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_notifLoading)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: CircularProgressIndicator(color: ThemedColors.bg(const Color(0xFF6366F1))),
            ),
          )
        else if (_notifications.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: ThemedColors.line(const Color(0xFFFEF3C7)), width: 3),
            ),
            child: Column(
              children: [
                const Text('🔔', style: TextStyle(fontSize: 40)),
                const SizedBox(height: 12),
                Text('No notifications yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                const SizedBox(height: 4),
                Text('Assessment completions will appear here.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: ThemedColors.line(const Color(0xFFFEF3C7)), width: 3),
            ),
            child: Column(
              children: _notifications.map((n) => _buildFullNotificationItem(n)).toList(),
            ),
          ),
        if (_showBadgeModal != null) _buildBadgeModal(),
      ],
    );
  }

  Widget _buildFullNotificationItem(_Notification n) {
    final emoji = n.type == 'achievement'
        ? '🏆'
        : n.type == 'alert'
            ? '⚠️'
            : n.type == AssignmentReportNotifier.type
                ? '📋'
                : '💬';
    final isReplying = _replyingToNotification == n.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: n.read ? ThemedColors.bg(Colors.white) : ThemedColors.bg(const Color(0xFFFFFBEB)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: n.read ? ThemedColors.line(const Color(0xFFF3F4F6)) : ThemedColors.line(const Color(0xFFFDE68A)), width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Text.rich (not RichText) so the chosen font and text size apply.
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF333333)), fontWeight: FontWeight.w600),
                        children: [
                          TextSpan(text: n.student, style: const TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(text: ' ${n.message}'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(n.time, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
              if (!n.read)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFCA5A5)), borderRadius: BorderRadius.circular(10), border: Border.all(color: ThemedColors.line(const Color(0xFFFEE2E2)), width: 2)),
                  child: Text('NEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF7F1D1D)))),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Action buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (n.report != null) ReportActions(report: n.report!),
              if (n.type == 'message')
                GestureDetector(
                  onTap: () => setState(() => _replyingToNotification = n.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFF6366F1)), width: 2)),
                    child: Text('💬 Reply', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6366F1)))),
                  ),
                ),
            ],
          ),
          // Reply area
          if (isReplying) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF9FAFB)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replyController,
                          decoration: InputDecoration(
                            hintText: 'Write your reply...',
                            hintStyle: TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF)), fontSize: 13),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => setState(() => _isRecording = !_isRecording),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _isRecording ? ThemedColors.bg(const Color(0xFFFEE2E2)) : ThemedColors.bg(Colors.white),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _isRecording ? ThemedColors.line(const Color(0xFFEF4444)) : ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                          ),
                          child: Icon(_isRecording ? Icons.stop_circle_outlined : Icons.mic_outlined,
                              size: 18, color: _isRecording ? ThemedColors.fg(const Color(0xFFEF4444)) : ThemedColors.fg(const Color(0xFF6B7280))),
                        ),
                      ),
                    ],
                  ),
                  if (_isRecording)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [
                        const Text('🔴', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 4),
                        Text('Recording...', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFFEF4444)))),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() { _replyingToNotification = null; _replyController.clear(); _isRecording = false; }),
                        child: Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      ),
                      const SizedBox(width: 16),
                      GestureDetector(
                        onTap: () => setState(() { _replyingToNotification = null; _replyController.clear(); }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF6366F1)), borderRadius: BorderRadius.circular(10)),
                          child: Row(children: [
                            Icon(Icons.send, size: 12, color: ThemedColors.fg(Colors.white)),
                            const SizedBox(width: 4),
                            Text('Send', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── ROSTER ──────────────────────────────────────────────────────────────────

  Widget _buildRoster() {
    // Students who need attention first, then highest score; no games last.
   // AFTER
    final sorted = [..._visibleSkills]..sort((a, b) {
      final x = a.overall, y = b.overall;
      if (x == null || y == null) return x == null ? (y == null ? a.name.compareTo(b.name) : 1) : -1;
      if (x < 60 && y >= 60) return -1;
      if (x >= 60 && y < 60) return 1;
      return y - x;
    });
    final q = _rosterSearchQuery.toLowerCase();
    final filtered = q.isEmpty ? sorted : sorted.where((s) => s.name.toLowerCase().contains(q)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: () => _handleViewChange('overview'),
              child: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 26),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Student Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
             // AFTER
                Text('${_visibleSkills.length} students', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Search
        Container(
          padding: const EdgeInsets.only(left: 16),
          decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(24), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
          child: Row(
            children: [
              Icon(Icons.search, color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _rosterSearchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search students...',
                    hintStyle: TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF)), fontSize: 14),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFF6366F1)), width: 2)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_classSkillsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('No students found.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))))),
          )
        else
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: filtered.asMap().entries.map((entry) {
                  final i = entry.key;
                  final s = entry.value;
                  final overall = s.overall;
                  final needsAttention = overall != null && overall < 60;
                  final statusIcon = overall == null ? '💤' : overall >= 85 ? '🔥' : needsAttention ? '⚠️' : '👍';

                  return GestureDetector(
                    onTap: () => _openStudentProfile(s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: needsAttention ? ThemedColors.bg(const Color(0xFFFFF7ED)) : ThemedColors.bg(Colors.white),
                        border: i < filtered.length - 1 ? Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFF3F4F6)))) : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44, height: 44,
                            decoration: BoxDecoration(
                              color: needsAttention ? ThemedColors.bg(const Color(0xFFFED7AA)) : ThemedColors.bg(const Color(0xFFE0E7FF)),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                                Text(
                                  s.gamesPlayed == 0 || s.lastActive == null
                                      ? 'No games played yet'
                                      : '${s.gamesPlayed} ${s.gamesPlayed == 1 ? 'game' : 'games'} · last played ${DateFormat('MMM d').format(s.lastActive!.toLocal())}',
                                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280))),
                                ),
                              ],
                            ),
                          ),
                          Text(statusIcon, style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: overall == null
                                  ? ThemedColors.bg(const Color(0xFFD1D5DB))
                                  : needsAttention ? ThemedColors.bg(const Color(0xFFFCA5A5)) : ThemedColors.bg(const Color(0xFFA5B4FC)),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(overall == null ? '–' : '$overall%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right, color: ThemedColors.fg(const Color(0xFF9CA3AF)), size: 20),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  /// Opens the chat between this teacher and the given student's parent.
  Future<void> _openParentChat(StudentSkills s) async {
    if (_openingChat) return;
    _openingChat = true;
    try {
      final links = await MessagingService.myLinks();
      final match = links.where((l) => l.childId == s.id).toList();

      if (!mounted) return;

      if (match.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("${s.name}'s parent hasn't connected with you yet.")),
        );
        return;
      }

      final link = match.firstWhere(
            (l) => l.isAccepted,
        orElse: () => match.first,
      );

      if (!link.isAccepted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(link.isPending
                ? "Your connection request with ${link.parentName} is still pending."
                : "This connection is no longer active."),
          ),
        );
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => ChatRoomScreen(
            link: link,
            onBack: () => Navigator.of(ctx).pop(),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open chat: $e')),
      );
    } finally {
      _openingChat = false;
    }
  }

  /// Opens the Student Details page for one child and loads their latest games.
  Future<void> _openStudentProfile(StudentSkills s) async {
    setState(() {
      _profileReturnView = _activeView == 'student-profile' ? _profileReturnView : _activeView;
      _profileStudent = s;
      _recent = [];
      _recentLoading = true;
    });
    _handleViewChange('student-profile');
    final rows = await TeacherAssignmentService.recentActivity(s.id);
    if (!mounted || _profileStudent?.id != s.id) return;
    setState(() {
      _recent = rows;
      _recentLoading = false;
    });
  }

  /// Average of every child's score in [subject]; null if nobody played it.
  int? _classAverage(String subject) {
    final v = [for (final c in _classSkills) if (c.skills[subject] != null) c.skills[subject]!];
    return v.isEmpty ? null : (v.reduce((a, b) => a + b) / v.length).round();
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    if (d.inDays == 1) return '1 day ago';
    if (d.inDays < 7) return '${d.inDays} days ago';
    return DateFormat('MMM d').format(t.toLocal());
  }

  // ─── STUDENT PROFILE ─────────────────────────────────────────────────────────

  Widget _buildStudentProfile() {
    final s = _profileStudent;
    if (s == null) return const SizedBox();

    final mine = [
      for (final b in _assignments)
        for (final a in b.items)
          if (a.childId == s.id) a,
    ];
    final done = mine.where((a) => a.isDone).length;
    final pending = mine.where((a) => !a.isDone).toList();
    final ratio = mine.isEmpty ? 0.0 : done / mine.length;

    final played = [
      for (final subject in StudentSkills.subjects)
        if (s.skills[subject] != null) (subject: subject, score: s.skills[subject]!),
    ]..sort((a, b) => b.score - a.score);

    final cardDecoration = BoxDecoration(
      color: ThemedColors.bg(Colors.white),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _handleViewChange(_profileReturnView),
          child: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 26),
        ),
        const SizedBox(height: 16),
        // Profile header card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Column(
            children: [
              Container(
                width: 80, height: 80,
                decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), shape: BoxShape.circle),
                child: Center(
                  child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                      style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA)))),
                ),
              ),
              const SizedBox(height: 10),
              Text(s.name, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              if (s.grade != null || s.age != null)
                Text(
                  [if (s.grade != null) 'Grade ${s.grade}', if (s.age != null) '${s.age} years old'].join(' • '),
                  style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _openParentChat(s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF6366F1)), borderRadius: BorderRadius.circular(24)),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.chat_bubble_outline, color: ThemedColors.fg(Colors.white), size: 16),
                          const SizedBox(width: 6),
                          Flexible(child: Text('Message Parent', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white)))),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _openCreateAssignment([s.id]),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF10B981)), borderRadius: BorderRadius.circular(24)),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add, color: ThemedColors.fg(Colors.white), size: 16),
                          const SizedBox(width: 6),
                          Flexible(child: Text('Assign Task', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white)))),
                        ]),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Performance vs Class Average
        Container(
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Performance vs. Class Average', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              Text('Individual scores vs class', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
              const SizedBox(height: 16),
              for (final subject in StudentSkills.subjects)
                _buildVsClassRow(subject, s.skills[subject], _classAverage(subject)),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: _buildDotLegend(ThemedColors.bg(const Color(0xFF8B5CF6)), s.name)),
                  const SizedBox(width: 20),
                  _buildDotLegend(ThemedColors.bg(const Color(0xFFD1D5DB)), 'Class Average'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Assignment tracker
        Container(
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Assignment Tracker', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 16),
              Row(
                children: [
                  SizedBox(
                    width: 110, height: 110,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: ratio,
                          strokeWidth: 10,
                          backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
                          valueColor: AlwaysStoppedAnimation<Color>(ThemedColors.bg(const Color(0xFF10B981))),
                        ),
                        Center(child: Text(mine.isEmpty ? '–' : '${(ratio * 100).round()}%',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF10B981))))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mine.isEmpty ? 'No assignments yet' : '$done/${mine.length} Assignments Completed',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                        if (mine.isNotEmpty)
                          Text('${pending.length} ${pending.length == 1 ? 'assignment' : 'assignments'} remaining',
                              style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                        const SizedBox(height: 8),
                        Divider(color: ThemedColors.line(const Color(0xFFF3F4F6))),
                        Text('Average Game Score', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
                        Text(s.overall == null ? '–' : '${s.overall}%',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF10B981)))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _openAssignmentsFor(s),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
                  child: Center(child: Text('View All Assignments →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF6B7280))))),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // AI Insights, worked out from the child's own scores.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFFFBEB)), borderRadius: BorderRadius.circular(24), border: Border.all(color: ThemedColors.line(const Color(0xFFFDE68A)), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: ThemedColors.fg(const Color(0xFFF59E0B)), size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Dyssist AI Analysis', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF92400E))))),
                ],
              ),
              const SizedBox(height: 12),
              if (played.isEmpty)
                _buildInsight(ThemedColors.fg(const Color(0xFF9CA3AF)), 'No games played yet. Insights appear once ${s.name} plays.')
              else ...[
                _buildInsight(ThemedColors.bg(const Color(0xFF10B981)), () {
                  final best = played.first;
                  final avg = _classAverage(best.subject);
                  final diff = avg == null ? '' : ' (${best.score - avg >= 0 ? '+' : ''}${best.score - avg}% vs class)';
                  return '${s.name} is strongest in ${best.subject} at ${best.score}%$diff.';
                }()),
                if (played.length > 1) ...[
                  const SizedBox(height: 8),
                  _buildInsight(ThemedColors.bg(const Color(0xFFF59E0B)),
                      'Needs more practice in ${played.last.subject} (${played.last.score}%).'),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Recent Activity
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recent Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 12),
              if (_recentLoading)
                const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: CircularProgressIndicator()))
              else if (_recent.isEmpty)
                Text('No games played yet.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))))
              else
                for (final (i, r) in _recent.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _buildActivityItem(i.isEven ? '🎯' : '✨', r.activityName,
                      r.accuracy == null ? '–' : '${r.accuracy}%', _ago(r.completedAt),
                      sessionId: r.sessionId, childName: _profileStudent?.name),
                ],
              const SizedBox(height: 14),
              _detailedViewButton('Activities', ActivityFilter.games, s, const Color(0xFF6366F1)),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Recent Assessments, read from the database.
        RecentActivityCard(
          key: ValueKey('assessments-${s.id}'),
          childId: s.id,
          childName: s.name,
          filter: ActivityFilter.assessments,
          title: 'Recent Assessments',
          footer: _detailedViewButton('Assessments', ActivityFilter.assessments, s, const Color(0xFFF59E0B)),
        ),
        const SizedBox(height: 12),

        // Active Assignments
        Container(
          padding: const EdgeInsets.all(18),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('Active Assignments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEF3C7)), borderRadius: BorderRadius.circular(20)),
                    child: Text('${pending.length} Pending', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF92400E)))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (pending.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Nothing pending.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                )
              else
                for (final (i, a) in pending.indexed) ...[
                  if (i > 0) Divider(color: ThemedColors.line(const Color(0xFFF3F4F6))),
                  _buildActiveAssignmentItem(
                    i == 0 ? Icons.assignment_outlined : Icons.description_outlined,
                    i == 0 ? ThemedColors.bg(const Color(0xFFEEF2FF)) : ThemedColors.bg(const Color(0xFFF3F4F6)),
                    i == 0 ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF6B7280)),
                    a.displayTitle,
                    a.dueDate == null ? 'No due date' : 'Due: ${DateFormat('MMMM d, yyyy').format(a.dueDate!)}',
                    'Not Started', ThemedColors.bg(const Color(0xFFF3F4F6)), ThemedColors.fg(const Color(0xFF6B7280)),
                  ),
                ],
              const SizedBox(height: 14),
              _assignmentsDetailedButton(s, mine, cardDecoration),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVsClassRow(String subject, int? mine, int? cls) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(subject, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF374151))))),
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(text: mine == null ? 'Not played' : '$mine%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: mine == null ? ThemedColors.fg(const Color(0xFF9CA3AF)) : ThemedColors.fg(const Color(0xFF8B5CF6)))),
                    TextSpan(text: ' vs ', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                    TextSpan(text: cls == null ? '–' : '$cls%', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Stack(
            children: [
              Container(height: 10, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE5E7EB)), borderRadius: BorderRadius.circular(5))),
              FractionallySizedBox(
                widthFactor: (cls ?? 0).clamp(0, 100) / 100,
                child: Container(height: 10, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFD1D5DB)), borderRadius: BorderRadius.circular(5))),
              ),
              FractionallySizedBox(
                widthFactor: (mine ?? 0).clamp(0, 100) / 100,
                child: Container(height: 10, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFF8B5CF6)), borderRadius: BorderRadius.circular(5))),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInsight(Color dot, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 10, height: 10, margin: const EdgeInsets.only(top: 5), decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF78350F)), height: 1.5))),
      ],
    );
  }

  /// "Detailed View" button: every game or assessment [s] has done, in
  /// the same rows as Recent Activity.
  Widget _detailedViewButton(String label, ActivityFilter filter, StudentSkills s, Color color) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: ThemedColors.bg(const Color(0xFFF9FAFB)),
          appBar: AppBar(
            title: Text('${s.name} – $label'),
            backgroundColor: ThemedColors.bg(Colors.white),
            foregroundColor: ThemedColors.fg(const Color(0xFF333333)),
            elevation: 0,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: RecentActivityCard(
              childId: s.id,
              childName: s.name,
              filter: filter,
              limit: 1000,
              title: 'All $label',
            ),
          ),
        ),
      )),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
        child: Center(child: Text('$label – Detailed View →', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white))),
      ),
    );
  }

  /// "Assignments – Detailed View": every assignment given to [s], done or
  /// not, in the same rows as Active Assignments.
  Widget _assignmentsDetailedButton(StudentSkills s, List<TeacherAssignment> mine, BoxDecoration cardDecoration) {
    final all = [...mine]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: ThemedColors.bg(const Color(0xFFF9FAFB)),
          appBar: AppBar(
            title: Text('${s.name} – Assignments'),
            backgroundColor: ThemedColors.bg(Colors.white),
            foregroundColor: ThemedColors.fg(const Color(0xFF333333)),
            elevation: 0,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: cardDecoration,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('All Assignments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEEF2FF)), borderRadius: BorderRadius.circular(20)),
                        child: Text('${all.length} Total', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF4F46E5)))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (all.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('No assignments yet.', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    )
                  else
                    for (final (i, a) in all.indexed) ...[
                      if (i > 0) Divider(color: ThemedColors.line(const Color(0xFFF3F4F6))),
                      _buildActiveAssignmentItem(
                        a.isDone ? Icons.check_circle_outline : Icons.assignment_outlined,
                        a.isDone ? ThemedColors.bg(const Color(0xFFD1FAE5)) : ThemedColors.bg(const Color(0xFFEEF2FF)),
                        a.isDone ? ThemedColors.fg(const Color(0xFF10B981)) : ThemedColors.bg(const Color(0xFF6366F1)),
                        a.displayTitle,
                        a.isDone && a.completedAt != null
                            ? 'Completed: ${DateFormat('MMMM d, yyyy').format(a.completedAt!.toLocal())}'
                            : a.dueDate == null ? 'No due date' : 'Due: ${DateFormat('MMMM d, yyyy').format(a.dueDate!)}',
                        a.isDone ? 'Completed' : a.isOverdue ? 'Overdue' : 'Not Started',
                        a.isDone ? ThemedColors.bg(const Color(0xFFD1FAE5)) : a.isOverdue ? ThemedColors.bg(const Color(0xFFFEE2E2)) : ThemedColors.bg(const Color(0xFFF3F4F6)),
                        a.isDone ? ThemedColors.fg(const Color(0xFF065F46)) : a.isOverdue ? ThemedColors.fg(const Color(0xFFB91C1C)) : ThemedColors.fg(const Color(0xFF6B7280)),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
      )),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(16)),
        child: const Center(child: Text('Assignments – Detailed View →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white))),
      ),
    );
  }

  Widget _buildActivityItem(String emoji, String title, String score, String time,
      {String? sessionId, String? childName}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF9FAFB)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(10)),
            child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(time, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFA5B4FC)), borderRadius: BorderRadius.circular(20)),
            child: Text(score, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
          ),
          // Full report for this game, on the right of each activity.
          if (sessionId != null)
            ReportActions.load(
              loader: () => SessionReportLoader.load(sessionId, childName: childName),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveAssignmentItem(IconData icon, Color iconBg, Color iconColor, String title, String due, String status, Color statusBg, Color statusText) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                Text(due, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFFF97316)))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(20)),
            child: Text(status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: statusText)),
          ),
        ],
      ),
    );
  }

  // ─── MESSAGES PLACEHOLDER ────────────────────────────────────────────────────

  Widget _buildMessagesPlaceholder() {
    return Scaffold(
      backgroundColor: ThemedColors.bg(Colors.white),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => _handleViewChange(_previousView),
                    child: Icon(Icons.arrow_back, color: ThemedColors.fg(const Color(0xFF6B7280)), size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Messages', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))))),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('💬', style: TextStyle(fontSize: 64)),
                    const SizedBox(height: 16),
                    Text('Messages', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('Connect your TeacherMessagesTab here', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── SIDEBARS ────────────────────────────────────────────────────────────────

  Widget _buildNavSidebarOverlay() {
    return TeacherSideNav(
      isOpen: _showNavigationSidebar,
      onClose: () => setState(() => _showNavigationSidebar = false),
      onNavigate: (destination) {
        setState(() => _showNavigationSidebar = false);
        switch (destination) {
          case 'profile':
            Navigator.pushNamed(context, AppRoutes.teacherProfile);
            break;
          case 'notifications':
            _handleViewChange('notifications');
            break;
          case 'settings':
            Navigator.pushNamed(context, AppRoutes.teacherSettings);
            break;
          case 'logout':
            setState(() => _showLogoutConfirm = true);
            break;
        }
      },
      unreadNotifications: _notifications.where((n) => !n.read).length,
      groups: _groups.map((g) => Group(
        id: g.id,
        name: g.name,
        studentCount: g.studentCount,
        color: g.color,
      )).toList(),
     // AFTER
      selectedClass: _selectedClass,
      onClassSelect: _selectGroup,
      totalStudents: _classSkills.length,
      onCreateGroup: () => _openGroupEditor(),
      onManageGroup: (id) {
        for (final g in _teacherGroups) {
          if (g.id == id) {
            _openGroupEditor(existing: g);
            return;
          }
        }
      },
    );
  }

  Widget _buildNavItem(IconData icon, String label, VoidCallback onTap, {Color color = const Color(0xFF333333)}) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color)),
      onTap: onTap,
    );
  }

  Widget _buildClassSidebarOverlay() {
    return GestureDetector(
      onTap: () => setState(() => _showSidebar = false),
      child: Container(
        color: ThemedColors.bg(Colors.black).withValues(alpha:0.4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: 300,
              height: double.infinity,
              color: ThemedColors.bg(Colors.white),
              padding: const EdgeInsets.all(20),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(child: Text('My Classes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                        GestureDetector(
                          onTap: () => setState(() => _showSidebar = false),
                          child: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildClassItem(null, 'All Classes', 'All students'),
                    ..._groups.map((g) => _buildClassItem(g.id, g.name, '${g.studentCount} students', color: g.color)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

// AFTER
  Widget _buildClassItem(String? id, String name, String subtitle, {Color color = const Color(0xFFE0E7FF)}) {
    final isSelected = _selectedClass == id;
    return GestureDetector(
      onTap: () => setState(() { _selectedClass = id; _showSidebar = false; }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.3) : ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? color : ThemedColors.line(const Color(0xFFE5E7EB)), width: 3),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TextStyle(fontSize: 14, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, color: ThemedColors.fg(const Color(0xFF4338CA)), size: 20),
          ],
        ),
      ),
    );
  }

  // ─── MODALS ──────────────────────────────────────────────────────────────────

  Widget _buildAIModal() {
    return GestureDetector(
      onTap: () => setState(() => _showAIExplanation = null),
      child: Container(
        color: ThemedColors.bg(Colors.black).withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              constraints: BoxConstraints(
                maxWidth: 760,
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(24), border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 48, height: 48, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFC7D2FE)), width: 3)), child: const Center(child: Text('🤖', style: TextStyle(fontSize: 24)))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('AI Explanation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                        Text('Understanding your data', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                      ])),
                      GestureDetector(onTap: () => setState(() => _showAIExplanation = null), child: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Real overview from every child's saved results, then a
                  // conversation. Replaces three cards of fixed sample text.
                  Flexible(child: ClassAiChat(color: ThemedColors.bg(const Color(0xFF4338CA)), childIds: _selectedGroupIds)),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showAIExplanation = null),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)), child: Text('Close', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280))))),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateGroupModal() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    return GestureDetector(
      onTap: () => setState(() => _showCreateGroup = false),
      child: Container(
        color: ThemedColors.bg(Colors.black).withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(24), border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('👥 Create New Group', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 16),
                  Text('Group Name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      hintText: 'e.g., Grade 3 - Group B',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Add Students (emails)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
                  const SizedBox(height: 6),
                  TextField(
                    controller: emailCtrl,
                    decoration: InputDecoration(
                      hintText: 'student@email.com, ...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 3)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showCreateGroup = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)), child: Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280))))),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => setState(() => _showCreateGroup = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE0E7FF)), borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemedColors.line(const Color(0xFFC7D2FE)), width: 2)), child: Text('Create Group', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF4338CA))))),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageModal() {
    return GestureDetector(
      onTap: () => setState(() => _showMessageModal = false),
      child: Container(
        color: ThemedColors.bg(Colors.black).withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(24), border: Border.all(color: ThemedColors.line(const Color(0xFFDBEAFE)), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('💬 Send Message', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 16),
                  Text('To', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(border: Border.all(color: ThemedColors.line(const Color(0xFFDBEAFE)), width: 3), borderRadius: BorderRadius.circular(14)),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        hint: const Text('Select student/parent...'),
                        items: _students.map((s) => DropdownMenuItem(value: s.name, child: Text('${s.name} (Parent)'))).toList(),
                        onChanged: (_) {},
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Message', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
                  const SizedBox(height: 6),
                  TextField(
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Type your message here...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFDBEAFE)), width: 3)),
                      contentPadding: const EdgeInsets.all(14),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showMessageModal = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)), child: Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280))))),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _showMessageModal = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFDBEAFE)), borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemedColors.line(const Color(0xFFBFDBFE)), width: 2)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.send, size: 14, color: ThemedColors.fg(const Color(0xFF1E40AF))),
                            const SizedBox(width: 6),
                            Text('Send Message', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF1E40AF)))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadgeModal() {
    return GestureDetector(
      onTap: () => setState(() => _showBadgeModal = null),
      child: Container(
        color: ThemedColors.bg(Colors.black).withValues(alpha:0.5),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: ThemedColors.bg(Colors.white),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text('Assign Badge ⭐', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))))),
                      GestureDetector(onTap: () => setState(() => _showBadgeModal = null), child: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Select Rating', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) => GestureDetector(
                      onTap: () => setState(() => _selectedStars = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(
                          i < _selectedStars ? Icons.star : Icons.star_border,
                          color: i < _selectedStars ? ThemedColors.fg(const Color(0xFFF59E0B)) : ThemedColors.fg(const Color(0xFFD1D5DB)),
                          size: 40,
                        ),
                      ),
                    )),
                  ),
                  const SizedBox(height: 16),
                  Text('Add a comment (optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _badgeCommentController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Great job on completing the assignment!',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: _selectedStars == 0 ? null : () => setState(() {
                      _badgeAssigned.add(_showBadgeModal!);
                      _showBadgeModal = null;
                      _selectedStars = 0;
                      _badgeCommentController.clear();
                    }),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: _selectedStars > 0 ? ThemedColors.bg(const Color(0xFFF59E0B)) : ThemedColors.bg(const Color(0xFFD1D5DB)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(child: Text('Assign Badge', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white)))),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutDialog() {
    return Container(
      color: ThemedColors.bg(Colors.black).withValues(alpha:0.4),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(40),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(20)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Confirm Logout', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              const SizedBox(height: 8),
              Text('Are you sure you want to logout? Any unsaved changes will be lost.', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showLogoutConfirm = false),
                      child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)), width: 2)), child: Center(child: Text('Cancel', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () { setState(() => _showLogoutConfirm = false); widget.onLogout(); },
                      child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEF4444)), borderRadius: BorderRadius.circular(12)), child: Center(child: Text('Logout', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(Colors.white))))),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}