import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import 'submissions_tracker_screen.dart';
import '../../widgets/teacher_messages_tab.dart';
import '../../widgets/teacher_side_nav.dart';
import 'assignment_details_screen.dart';
import '../../widgets/assignments_detail_view.dart';
import 'student_history_screen.dart';
import 'create_assignment_screen.dart';
import '../../services/notification_service.dart';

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

class _Group {
  final int id;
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

class _Assignment {
  final int id;
  final String title;
  final String group;
  final String dueDate;
  final int completed;
  final int total;
  final String status;
  final Color color;
  final String iconType;

  const _Assignment({
    required this.id,
    required this.title,
    required this.group,
    required this.dueDate,
    required this.completed,
    required this.total,
    required this.status,
    required this.color,
    required this.iconType,
  });
}

class _Notification {
  final int id;
  final String type;
  final String student;
  final String message;
  final String time;
  final bool read;

  const _Notification({
    required this.id,
    required this.type,
    required this.student,
    required this.message,
    required this.time,
    required this.read,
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
  _Student? _selectedStudent;
  int? _selectedClass;
  String _rosterSearchQuery = '';
  bool _showSubmissionsTracker = false;
  _Assignment? _selectedAssignment;
  int? _replyingToNotification;
  final _replyController = TextEditingController();
  bool _isRecording = false;
  int? _showBadgeModal;
  int _selectedStars = 0;
  final _badgeCommentController = TextEditingController();
  final Set<int> _badgeAssigned = {};
  bool _showLogoutConfirm = false;
  bool _showSidebar = false;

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

  final List<_Group> _groups = const [
    _Group(id: 1, name: 'Grade 3 - Group A', studentCount: 12, avgProgress: 75, color: Color(0xFFA5B4FC), emoji: '📘'),
    _Group(id: 2, name: 'Advanced Readers', studentCount: 8, avgProgress: 88, color: Color(0xFFA7F3D0), emoji: '📗'),
    _Group(id: 3, name: 'Phonics Focus', studentCount: 10, avgProgress: 68, color: Color(0xFFFDE68A), emoji: '📙'),
  ];

  final List<_Assignment> _assignments = const [
    _Assignment(id: 1, title: 'Phonics Practice Module', group: 'Grade 3 - Group A', dueDate: 'Feb 28, 2026', completed: 8, total: 12, status: 'active', color: Color(0xFFA5B4FC), iconType: 'sparkles'),
    _Assignment(id: 2, title: 'Reading Comprehension Test', group: 'Advanced Readers', dueDate: 'Mar 2, 2026', completed: 5, total: 8, status: 'active', color: Color(0xFFA7F3D0), iconType: 'target'),
    _Assignment(id: 3, title: 'Spelling Challenge', group: 'Phonics Focus', dueDate: 'Feb 25, 2026', completed: 10, total: 10, status: 'completed', color: Color(0xFFFDE68A), iconType: 'zap'),
  ];

  List<_Notification> _notifications = [];
  bool _notifLoading = true;

  List<_Student> get _filteredStudents => _selectedClass == null
      ? _students
      : _students.where((s) => s.groupId == _selectedClass).toList();

  _Group? get _currentClass => _selectedClass == null
      ? null
      : _groups.firstWhere((g) => g.id == _selectedClass, orElse: () => _groups.first);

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

  @override
  void initState() {
    super.initState();
    _loadNotifications();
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
          return _Notification(
            id: e.key + 1,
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

  @override
  void dispose() {
    _replyController.dispose();
    _badgeCommentController.dispose();
    super.dispose();
  }

  // ─── Icon config ────────────────────────────────────────────────────────────

  Map<String, dynamic> _getAssignmentIcon(String iconType) {
    switch (iconType) {
      case 'target':
        return {'gradient': [const Color(0xFF10B981), const Color(0xFF34D399)], 'icon': Icons.track_changes};
      case 'zap':
        return {'gradient': [const Color(0xFF8B5CF6), const Color(0xFFA78BFA)], 'icon': Icons.bolt};
      default:
        return {'gradient': [const Color(0xFFFF6B6B), const Color(0xFFFF8E53)], 'icon': Icons.auto_awesome};
    }
  }

  // ─── BUILD ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isMessages = _activeView == 'messages' || _activeView == 'assignment-history';

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F8),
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
          )
              : _showSubmissionsTracker && _selectedAssignment != null
              ? _buildActiveView()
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
    if (_showSubmissionsTracker && _selectedAssignment != null) {
      return SubmissionsTrackerScreen(
        assignment: SubmissionsAssignment(
          id: _selectedAssignment!.id,
          title: _selectedAssignment!.title,
          group: _selectedAssignment!.group,
          dueDate: _selectedAssignment!.dueDate,
          totalStudents: _selectedAssignment!.total,
        ),
        onBack: () => setState(() => _showSubmissionsTracker = false),
      );
    }
    switch (_activeView) {
      case 'overview': return _buildOverview();
      case 'students': return _buildStudents();
      case 'assignments': return _buildAssignments();
      case 'analytics': return _buildAnalytics();
      case 'notifications': return _buildNotifications();
      case 'roster': return _buildRoster();
      case 'student-profile': return _buildStudentProfile();
      default: return _buildOverview();
    }
  }

  // ─── HEADER ─────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final unread = _notifications.where((n) => !n.read).length;
    return Container(
      color: Colors.white,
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
                    child: const Icon(Icons.menu, color: Color(0xFF6366F1), size: 26),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Good morning, Ms. Thompson!',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Color(0xFF333333)),
                      overflow: TextOverflow.ellipsis,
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
                          TextSpan(text: _currentClass!.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(0xFF333333))),
                          TextSpan(text: ' • ${_filteredStudents.length} students', style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    )
                        : Text('${_filteredStudents.length} students', style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                  ),
                  // Notifications button
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      GestureDetector(
                        onTap: () => _handleViewChange('notifications'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: const Icon(Icons.notifications_outlined, color: Color(0xFF6B7280), size: 22),
                        ),
                      ),
                      if (unread > 0)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(color: const Color(0xFFEF4444), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                            child: Center(child: Text('$unread', style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w700))),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => setState(() => _showLogoutConfirm = true),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFC7D2FE),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF6366F1), width: 2),
                      ),
                      child: const Center(child: Text('MT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF4338CA)))),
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
      color: Colors.white,
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: tabs.map((tab) {
                final isActive = _activeView == tab['id'];
                return GestureDetector(
                  onTap: () => _handleViewChange(tab['id'] as String),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(tab['icon'] as IconData, size: 16, color: isActive ? const Color(0xFF6366F1) : const Color(0xFF6B7280)),
                            const SizedBox(width: 6),
                            Text(
                              tab['label'] as String,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                                color: isActive ? const Color(0xFF6366F1) : const Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        if (isActive)
                          Container(height: 3, width: 60, decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(4))),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),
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
          children: [
            _buildStatCard('Total Students', '${_filteredStudents.length}', _selectedClass != null ? _currentClass?.name ?? '' : '+2 this month', '👥', const Color(0xFFE0E7FF), const Color(0xFFC7D2FE)),
            const SizedBox(width: 8),
            _buildStatCard('Class Average', '76%', '+5% improvement', '📈', const Color(0xFFFCE7F3), const Color(0xFFFBCFE8)),
            const SizedBox(width: 8),
            _buildStatCard('Active Today', '4', 'Students online', '🔥', const Color(0xFFDBEAFE), const Color(0xFFBFDBFE)),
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
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF333333))),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
              Text(subtitle, style: const TextStyle(fontSize: 9, color: Color(0xFF9CA3AF)), overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkillSpreadCard() {
    final subjects = ['Phonics', 'Reading', 'Spelling', 'Writing'];
    final scores = [
      [88.0, 82, 91, 78, 45],
      [85.0, 76, 68, 92, 58],
      [52.0, 78, 65, 88, 48],
      [81.0, 55, 87, 72, 68],
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE0E7FF), width: 3),
        boxShadow: [BoxShadow(color: const Color(0xFFA5B4FC).withOpacity(0.15), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFC7D2FE), width: 3)),
                child: const Icon(Icons.bar_chart, color: Color(0xFF6366F1), size: 22),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Class Skill Spread', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                    Text('Individual student positioning', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => _showAIExplanation = 'performance'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFC7D2FE), width: 3)),
                  child: const Row(
                    children: [
                      Icon(Icons.auto_awesome, size: 14, color: Color(0xFF4338CA)),
                      SizedBox(width: 4),
                      Text('AI Explain', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF4338CA))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Mastery zone label
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(20)),
              child: const Text('MASTERY ZONE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF065F46), letterSpacing: 0.5)),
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
                  Text(subjects[idx], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF374151))),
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
                            Positioned(top: 15, left: 0, right: 0, child: Container(height: 2, color: const Color(0xFFE5E7EB))),
                            // Mastery zone
                            Positioned(
                              top: 0, bottom: 0,
                              left: w * 0.75, right: 0,
                              child: Container(decoration: BoxDecoration(color: const Color(0xFFD1FAE5).withOpacity(0.4), borderRadius: BorderRadius.circular(8))),
                            ),
                            // Dots
                            ...scores[idx].map((score) {
                              final isStruggling = score < 60;
                              return Positioned(
                                left: w * score / 100 - 6,
                                top: 10,
                                child: Container(
                                  width: 12, height: 12,
                                  decoration: BoxDecoration(
                                    color: isStruggling ? const Color(0xFFFB923C) : const Color(0xFF8B5CF6),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                    boxShadow: [BoxShadow(color: (isStruggling ? const Color(0xFFFB923C) : const Color(0xFF8B5CF6)).withOpacity(0.4), blurRadius: 6)],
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
          const Divider(color: Color(0xFFF3F4F6)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildDotLegend(const Color(0xFF8B5CF6), 'On Track (60%+)'),
              const SizedBox(width: 24),
              _buildDotLegend(const Color(0xFFFB923C), 'Needs Attention (<60%)'),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: GestureDetector(
              onTap: () => _handleViewChange('roster'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE5E7EB), width: 2),
                ),
                child: const Text('View Student Details →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF4B5563))),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDotLegend(Color color, String label) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
      ],
    );
  }

  Widget _buildAlertsCard() {
    final unread = _notifications.where((n) => !n.read).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFEF3C7), width: 3),
        boxShadow: [BoxShadow(color: const Color(0xFFFEF3C7).withOpacity(0.3), blurRadius: 32, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A), width: 3)),
                child: const Icon(Icons.notifications_outlined, color: Color(0xFFD97706), size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Alerts 🔔', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                    Text('New notifications', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(0xFFFCA5A5), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFEE2E2), width: 3)),
                child: Text('${unread.length} NEW', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF7F1D1D))),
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
                color: const Color(0xFFFDE68A),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFCD34D), width: 3),
              ),
              child: const Center(child: Text('View All Notifications →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF92400E)))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem(_Notification n) {
    final emoji = n.type == 'achievement' ? '🏆' : n.type == 'alert' ? '⚠️' : '💬';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: n.read ? const Color(0xFFF9FAFB) : const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: n.read ? const Color(0xFFF3F4F6) : const Color(0xFFFDE68A), width: 3),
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
                RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 12, color: Color(0xFF333333), fontWeight: FontWeight.w600),
                    children: [
                      TextSpan(text: n.student, style: const TextStyle(fontWeight: FontWeight.w800)),
                      TextSpan(text: ' ${n.message}'),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(n.time, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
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
        color: const Color(0xFFE0E7FF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFC7D2FE), width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('⚡ Quick Actions', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF4338CA))),
          const SizedBox(height: 12),
          _buildActionButton('👥', 'New Group', Colors.white, const Color(0xFF4338CA), const Color(0xFFC7D2FE), () => setState(() => _showCreateGroup = true)),
          const SizedBox(height: 8),
          _buildActionButton('📝', 'New Assignment', const Color(0xFFC7D2FE), const Color(0xFF312E81), const Color(0xFFA5B4FC), () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateAssignmentScreen()),
          )),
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
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildAITipCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFDE68A), width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFDE68A), width: 3)),
                child: const Center(child: Text('🤖', style: TextStyle(fontSize: 20))),
              ),
              const SizedBox(width: 10),
              const Text('AI Smart Tip of the Day', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF78350F))),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Your class shows 23% better engagement during morning sessions (9-11 AM). Try scheduling complex activities during this golden hour! ⏰',
            style: TextStyle(fontSize: 12, color: Color(0xFF92400E), height: 1.5),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => setState(() => _showAIExplanation = 'ai-insight'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A), width: 3)),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Learn More', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD97706))),
                  SizedBox(width: 4),
                  Icon(Icons.bolt, size: 14, color: Color(0xFFD97706)),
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
        const Text('👥 Students', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
        const SizedBox(height: 4),
        Text('${_filteredStudents.length} students', style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
        const SizedBox(height: 16),
        ..._filteredStudents.map((s) => _buildStudentListItem(s)),
      ],
    );
  }

  Widget _buildStudentListItem(_Student student) {
    return GestureDetector(
      onTap: () => setState(() {
        _selectedStudent = student;
        _previousView = _activeView;
        _activeView = 'student-profile';
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF3F4F6), width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: const Color(0xFFE0E7FF), shape: BoxShape.circle),
              child: Center(child: Text(student.avatar, style: const TextStyle(fontSize: 22))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(student.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  Text('Grade ${student.grade}', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF)),
          ],
        ),
      ),
    );
  }

  // ─── ASSIGNMENTS ─────────────────────────────────────────────────────────────

  Widget _buildAssignments() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Assignments', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  Text('Manage and track learning activities', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateAssignmentScreen()),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(10)),
                child: const Row(
                  children: [
                    Icon(Icons.add, color: Colors.white, size: 18),
                    SizedBox(width: 6),
                    Text('New', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ..._assignments.map((a) => _buildAssignmentCard(a)),
      ],
    );
  }

  Widget _buildAssignmentCard(_Assignment assignment) {
    final cfg = _getAssignmentIcon(assignment.iconType);
    final pct = (assignment.completed / assignment.total * 100).round();
    final isCompleted = assignment.status == 'completed';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: cfg['gradient'] as List<Color>),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(cfg['icon'] as IconData, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(assignment.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF333333)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isCompleted ? const Color(0xFFD1FAE5) : const Color(0xFFE0E7FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(isCompleted ? 'Completed' : 'Active',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isCompleted ? const Color(0xFF047857) : const Color(0xFF4338CA))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.people_outline, size: 14, color: Color(0xFF9CA3AF)),
              const SizedBox(width: 4),
              Text(assignment.group, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
              const SizedBox(width: 16),
              const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF9CA3AF)),
              const SizedBox(width: 4),
              Text('Due: ${assignment.dueDate}', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: assignment.completed / assignment.total,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 4),
          Text('$pct% Complete (${assignment.completed}/${assignment.total})',
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280), fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => setState(() {
              _selectedAssignment = assignment;
              _showSubmissionsTracker = true;
            }),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('View Details', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF4338CA))),
                  SizedBox(width: 4),
                  Icon(Icons.open_in_new, size: 14, color: Color(0xFF4338CA)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── ANALYTICS ───────────────────────────────────────────────────────────────

  Widget _buildAnalytics() {
    final stats = [
      {'label': 'Class Average', 'value': '76%', 'trend': '+5%', 'bg': const Color(0xFFD1FAE5), 'border': const Color(0xFFBBF7D0), 'emoji': '📈'},
      {'label': 'Completion Rate', 'value': '82%', 'trend': '+3%', 'bg': const Color(0xFFE0E7FF), 'border': const Color(0xFFC7D2FE), 'emoji': '✅'},
      {'label': 'Active Students', 'value': '4/5', 'trend': '80%', 'bg': const Color(0xFFFEF3C7), 'border': const Color(0xFFFDE68A), 'emoji': '🔥'},
      {'label': 'Time Invested', 'value': '48h', 'trend': 'This week', 'bg': const Color(0xFFFCE7F3), 'border': const Color(0xFFFBCFE8), 'emoji': '⏰'},
    ];

    final weeklyData = [
      {'week': 'Wk1', 'Phonics': 72, 'Reading': 68, 'Spelling': 65, 'Writing': 63},
      {'week': 'Wk2', 'Phonics': 75, 'Reading': 70, 'Spelling': 66, 'Writing': 65},
      {'week': 'Wk3', 'Phonics': 76, 'Reading': 72, 'Spelling': 68, 'Writing': 66},
      {'week': 'Wk4', 'Phonics': 78, 'Reading': 73, 'Spelling': 69, 'Writing': 68},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('📊 Class Analytics', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
        const Text('Performance insights and trends', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
        const SizedBox(height: 16),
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
                Text(s['label'] as String, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                Text(s['value'] as String, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Color(0xFF333333))),
                Row(children: [
                  const Icon(Icons.trending_up, size: 12, color: Color(0xFF10B981)),
                  const SizedBox(width: 2),
                  Text(s['trend'] as String, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
                ]),
              ],
            ),
          )).toList(),
        ),
        const SizedBox(height: 16),
        // Weekly trend chart (custom bars)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE0E7FF), width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📈 Weekly Performance Trend', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              const Text('4-week progress across all learning areas', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
              const SizedBox(height: 20),
              SizedBox(
                height: 180,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: weeklyData.map((week) {
                    final subjects = [
                      {'key': 'Phonics', 'color': const Color(0xFF8B5CF6)},
                      {'key': 'Reading', 'color': const Color(0xFF10B981)},
                      {'key': 'Spelling', 'color': const Color(0xFFF59E0B)},
                      {'key': 'Writing', 'color': const Color(0xFFEF4444)},
                    ];
                    return Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: subjects.map((s) {
                              final val = (week[s['key'] as String] as int) / 100;
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1),
                                child: Container(
                                  width: 10,
                                  height: 160 * val,
                                  decoration: BoxDecoration(
                                    color: s['color'] as Color,
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 6),
                          Text(week['week'] as String, style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF), fontWeight: FontWeight.w600)),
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
                  _buildDotLegend(const Color(0xFF8B5CF6), 'Phonics'),
                  _buildDotLegend(const Color(0xFF10B981), 'Reading'),
                  _buildDotLegend(const Color(0xFFF59E0B), 'Spelling'),
                  _buildDotLegend(const Color(0xFFEF4444), 'Writing'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Quick-access roster
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFE0E7FF), width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('👥 Quick-Access Roster', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              Text('${_filteredStudents.length} students', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
              const SizedBox(height: 12),
              ..._filteredStudents.map((s) => GestureDetector(
                onTap: () => setState(() {
                  _selectedStudent = s;
                  _previousView = 'analytics';
                  _activeView = 'student-profile';
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: const Color(0xFFF3F4F6)))),
                  child: Row(
                    children: [
                      Container(
                        width: 40, height: 40,
                        decoration: const BoxDecoration(color: Color(0xFFE0E7FF), shape: BoxShape.circle),
                        child: Center(child: Text(s.avatar, style: const TextStyle(fontSize: 20))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333)))),
                      Text('Grade ${s.grade}', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF), size: 20),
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
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('🔔 Notifications', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  Text('Stay updated on student activities', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
                ],
              ),
            ),
            GestureDetector(
              onTap: _loadNotifications,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.refresh, color: Color(0xFF4338CA), size: 20),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_notifLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: CircularProgressIndicator(color: Color(0xFF6366F1)),
            ),
          )
        else if (_notifications.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFEF3C7), width: 3),
            ),
            child: const Column(
              children: [
                Text('🔔', style: TextStyle(fontSize: 40)),
                SizedBox(height: 12),
                Text('No notifications yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                SizedBox(height: 4),
                Text('Assessment completions will appear here.', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFFEF3C7), width: 3),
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
    final emoji = n.type == 'achievement' ? '🏆' : n.type == 'alert' ? '⚠️' : '💬';
    final isReplying = _replyingToNotification == n.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: n.read ? Colors.white : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: n.read ? const Color(0xFFF3F4F6) : const Color(0xFFFDE68A), width: 3),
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
                    RichText(
                      text: TextSpan(
                        style: const TextStyle(fontSize: 13, color: Color(0xFF333333), fontWeight: FontWeight.w600),
                        children: [
                          TextSpan(text: n.student, style: const TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(text: ' ${n.message}'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(n.time, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                  ],
                ),
              ),
              if (!n.read)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFFCA5A5), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFEE2E2), width: 2)),
                  child: const Text('NEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF7F1D1D))),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Action buttons
          Wrap(
            spacing: 8,
            children: [
              if (n.type == 'message')
                GestureDetector(
                  onTap: () => setState(() => _replyingToNotification = n.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF6366F1), width: 2)),
                    child: const Text('💬 Reply', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF6366F1))),
                  ),
                ),
              if (n.type == 'achievement' && !_badgeAssigned.contains(n.id))
                GestureDetector(
                  onTap: () => setState(() { _showBadgeModal = n.id; _selectedStars = 0; }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF59E0B), width: 2)),
                    child: const Text('⭐ Give Badge', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFF59E0B))),
                  ),
                ),
              if (_badgeAssigned.contains(n.id))
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFA7F3D0), width: 2)),
                  child: const Text('✅ Badge Assigned', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF065F46))),
                ),
            ],
          ),
          // Reply area
          if (isReplying) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replyController,
                          decoration: InputDecoration(
                            hintText: 'Write your reply...',
                            hintStyle: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB), width: 2)),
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
                            color: _isRecording ? const Color(0xFFFEE2E2) : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _isRecording ? const Color(0xFFEF4444) : const Color(0xFFE5E7EB), width: 2),
                          ),
                          child: Icon(_isRecording ? Icons.stop_circle_outlined : Icons.mic_outlined,
                              size: 18, color: _isRecording ? const Color(0xFFEF4444) : const Color(0xFF6B7280)),
                        ),
                      ),
                    ],
                  ),
                  if (_isRecording)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Row(children: [
                        Text('🔴', style: TextStyle(fontSize: 12)),
                        SizedBox(width: 4),
                        Text('Recording...', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFEF4444))),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() { _replyingToNotification = null; _replyController.clear(); _isRecording = false; }),
                        child: const Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                      ),
                      const SizedBox(width: 16),
                      GestureDetector(
                        onTap: () => setState(() { _replyingToNotification = null; _replyController.clear(); }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(10)),
                          child: const Row(children: [
                            Icon(Icons.send, size: 12, color: Colors.white),
                            SizedBox(width: 4),
                            Text('Send', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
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
    final sorted = [..._filteredStudents]..sort((a, b) {
      if (a.progress < 60 && b.progress >= 60) return -1;
      if (a.progress >= 60 && b.progress < 60) return 1;
      return b.progress - a.progress;
    });
    final filtered = _rosterSearchQuery.isEmpty
        ? sorted
        : sorted.where((s) => s.name.toLowerCase().contains(_rosterSearchQuery.toLowerCase())).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: () => _handleViewChange('overview'),
              child: const Icon(Icons.arrow_back, color: Color(0xFF6B7280), size: 26),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Student Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                Text('${_filteredStudents.length} students', style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Search
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
          child: Row(
            children: [
              const Icon(Icons.search, color: Color(0xFF9CA3AF), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _rosterSearchQuery = v),
                  decoration: const InputDecoration(
                    hintText: 'Search students...',
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: Color(0xFF9CA3AF), fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB))),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: filtered.asMap().entries.map((entry) {
                final i = entry.key;
                final s = entry.value;
                final needsAttention = s.progress < 60;
                final statusIcon = s.progress >= 85 ? '🔥' : needsAttention ? '⚠️' : '👍';

                return GestureDetector(
                  onTap: () => setState(() {
                    _selectedStudent = s;
                    _previousView = 'roster';
                    _activeView = 'student-profile';
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: needsAttention ? const Color(0xFFFFF7ED) : Colors.white,
                      border: i < filtered.length - 1 ? const Border(bottom: BorderSide(color: Color(0xFFF3F4F6))) : null,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(
                            color: needsAttention ? const Color(0xFFFED7AA) : const Color(0xFFE0E7FF),
                            shape: BoxShape.circle,
                          ),
                          child: Center(child: Text(s.avatar, style: const TextStyle(fontSize: 22))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(s.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF333333)))),
                        Text(statusIcon, style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: needsAttention ? const Color(0xFFFCA5A5) : const Color(0xFFA5B4FC),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('${s.progress}%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF), size: 20),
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

  // ─── STUDENT PROFILE ─────────────────────────────────────────────────────────

  Widget _buildStudentProfile() {
    final s = _selectedStudent;
    if (s == null) return const SizedBox();

    final performanceData = [
      {'subject': 'Phonics', 'student': 82.0, 'class': 78.0},
      {'subject': 'Reading', 'student': 76.0, 'class': 73.0},
      {'subject': 'Spelling', 'student': 74.0, 'class': 69.0},
      {'subject': 'Writing', 'student': 79.0, 'class': 68.0},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _handleViewChange('roster'),
          child: const Icon(Icons.arrow_back, color: Color(0xFF6B7280), size: 26),
        ),
        const SizedBox(height: 16),
        // Profile header card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
          child: Column(
            children: [
              Container(
                width: 80, height: 80,
                decoration: const BoxDecoration(color: Color(0xFFE0E7FF), shape: BoxShape.circle),
                child: Center(child: Text(s.avatar, style: const TextStyle(fontSize: 40))),
              ),
              const SizedBox(height: 10),
              Text(s.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              Text('Grade ${s.grade} • ${s.age} years old', style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showMessageModal = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(24)),
                        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.chat_bubble_outline, color: Colors.white, size: 16),
                          SizedBox(width: 6),
                          Text('Message Parent', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CreateAssignmentScreen()),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(24)),
                        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.add, color: Colors.white, size: 16),
                          SizedBox(width: 6),
                          Text('Assign Task', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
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
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Performance vs. Class Average', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              const Text('Individual scores vs class', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
              const SizedBox(height: 16),
              ...performanceData.map((d) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(d['subject'] as String, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                        RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(text: '${(d['student'] as double).toInt()}%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF8B5CF6))),
                              const TextSpan(text: ' vs ', style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                              TextSpan(text: '${(d['class'] as double).toInt()}%', style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Stack(
                      children: [
                        Container(height: 8, decoration: BoxDecoration(color: const Color(0xFFE5E7EB), borderRadius: BorderRadius.circular(4))),
                        FractionallySizedBox(
                          widthFactor: (d['class'] as double) / 100,
                          child: Container(height: 8, decoration: BoxDecoration(color: const Color(0xFFD1D5DB).withOpacity(0.7), borderRadius: BorderRadius.circular(4))),
                        ),
                        FractionallySizedBox(
                          widthFactor: (d['student'] as double) / 100,
                          child: Container(height: 8, decoration: BoxDecoration(color: const Color(0xFF8B5CF6), borderRadius: BorderRadius.circular(4))),
                        ),
                      ],
                    ),
                  ],
                ),
              )),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildDotLegend(const Color(0xFF8B5CF6), s.name),
                  const SizedBox(width: 20),
                  _buildDotLegend(const Color(0xFFD1D5DB), 'Class Average'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Assignment tracker
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Assignment Tracker', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              const SizedBox(height: 16),
              Row(
                children: [
                  SizedBox(
                    width: 100, height: 100,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: 0.85,
                          strokeWidth: 10,
                          backgroundColor: const Color(0xFFF3F4F6),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                        ),
                        const Center(child: Text('85%', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF10B981)))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('12/14 Assignments Completed', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                        const Text('2 assignments remaining', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                        const SizedBox(height: 12),
                        const Divider(color: Color(0xFFF3F4F6)),
                        const Text('Average Assignment Score', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
                        const Text('88%', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => StudentHistoryScreen(
                  studentId: s.id.toString(),
                  studentName: s.name,
                  studentAvatar: s.avatar,
                  studentAge: s.age,
                  studentGrade: s.grade,
                  onBack: () => Navigator.pop(context),
                ),
              ),
            ),

            child: Container(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
                  child: const Center(child: Text('View All Assignments →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)))),
                ),
              ),
          ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // AI Insights
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Color(0xFFF59E0B), size: 18),
                  SizedBox(width: 8),
                  Text('Dyssist AI Analysis', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF92400E))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 5), decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${s.name} excels in visual word recognition (+12% this week).', style: const TextStyle(fontSize: 13, color: Color(0xFF78350F), height: 1.5))),
                ],
              ),
              const SizedBox(height: 8),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 8, height: 8, child: DecoratedBox(decoration: BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle))),
                  SizedBox(width: 10),
                  Expanded(child: Text('Needs targeted practice with b/d letter reversals in spelling.', style: TextStyle(fontSize: 13, color: Color(0xFF78350F), height: 1.5))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Recent Activity
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recent Activity', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
              const SizedBox(height: 12),
              _buildActivityItem('🎯', 'Rhyme Time Rescue', '8/10', '2h ago'),
              const SizedBox(height: 8),
              _buildActivityItem('✨', 'Phonics Adventure', '7/10', '1 day ago'),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Active Assignments
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Active Assignments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(20)),
                    child: const Text('2 Pending', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF92400E))),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildActiveAssignmentItem(Icons.assignment_outlined, const Color(0xFFEEF2FF), const Color(0xFF6366F1), "Letter 'B' Tracing Practice", 'Due: Tomorrow', 'In Progress', const Color(0xFFFEF3C7), const Color(0xFF92400E)),
              const Divider(color: Color(0xFFF3F4F6)),
              _buildActiveAssignmentItem(Icons.description_outlined, const Color(0xFFF3F4F6), const Color(0xFF6B7280), 'Rhyming Words Quiz', 'Due: March 26, 2026', 'Not Started', const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivityItem(String emoji, String title, String score, String time) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(10)),
            child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                Text(time, style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFA5B4FC), borderRadius: BorderRadius.circular(20)),
            child: Text(score, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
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
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                Text(due, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFF97316))),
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
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => _handleViewChange(_previousView),
                    child: const Icon(Icons.arrow_back, color: Color(0xFF6B7280), size: 26),
                  ),
                  const SizedBox(width: 12),
                  const Text('Messages', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                ],
              ),
            ),
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('💬', style: TextStyle(fontSize: 64)),
                    SizedBox(height: 16),
                    Text('Messages', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                    Text('Connect your TeacherMessagesTab here', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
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
      selectedClass: _selectedClass,
      onClassSelect: (classId) => setState(() => _selectedClass = classId),
      totalStudents: _students.length,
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
        color: Colors.black.withValues(alpha:0.4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: 300,
              height: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.all(20),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('My Classes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        GestureDetector(
                          onTap: () => setState(() => _showSidebar = false),
                          child: const Icon(Icons.close, color: Color(0xFF6B7280)),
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

  Widget _buildClassItem(int? id, String name, String subtitle, {Color color = const Color(0xFFE0E7FF)}) {
    final isSelected = _selectedClass == id;
    return GestureDetector(
      onTap: () => setState(() { _selectedClass = id; _showSidebar = false; }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.3) : const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? color : const Color(0xFFE5E7EB), width: 3),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TextStyle(fontSize: 14, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600, color: const Color(0xFF333333))),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF))),
                ],
              ),
            ),
            if (isSelected) const Icon(Icons.check_circle, color: Color(0xFF4338CA), size: 20),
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
        color: Colors.black.withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE0E7FF), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFC7D2FE), width: 3)), child: const Center(child: Text('🤖', style: TextStyle(fontSize: 24)))),
                      const SizedBox(width: 12),
                      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('AI Explanation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                        Text('Understanding your data', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                      ])),
                      GestureDetector(onTap: () => setState(() => _showAIExplanation = null), child: const Icon(Icons.close, color: Color(0xFF6B7280))),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFF9FAFB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFF3F4F6), width: 3)),
                    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('📊 What does this show?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                      SizedBox(height: 6),
                      Text('This chart displays the average performance of your class across four key skill areas. The trend lines show improvement over the past 4 weeks.', style: TextStyle(fontSize: 13, color: Color(0xFF6B7280), height: 1.5)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFBBF7D0), width: 3)),
                    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('✅ Key Insights', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF065F46))),
                      SizedBox(height: 6),
                      Text('• Phonics shows the strongest improvement (+8 points)\n• All areas are trending upward\n• Writing needs additional focus (lowest at 68%)', style: TextStyle(fontSize: 13, color: Color(0xFF047857), height: 1.6)),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A), width: 3)),
                    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('💡 AI Recommendation', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF92400E))),
                      SizedBox(height: 6),
                      Text('Consider increasing writing practice activities by 20%. Students respond well to visual writing prompts.', style: TextStyle(fontSize: 13, color: Color(0xFFB45309), height: 1.5)),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showAIExplanation = null),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)), child: const Text('Close', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)))),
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
        color: Colors.black.withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE0E7FF), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('👥 Create New Group', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  const SizedBox(height: 16),
                  const Text('Group Name', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      hintText: 'e.g., Grade 3 - Group B',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE0E7FF), width: 3)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Add Students (emails)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                  const SizedBox(height: 6),
                  TextField(
                    controller: emailCtrl,
                    decoration: InputDecoration(
                      hintText: 'student@email.com, ...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE0E7FF), width: 3)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showCreateGroup = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)), child: const Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)))),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => setState(() => _showCreateGroup = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFE0E7FF), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFC7D2FE), width: 2)), child: const Text('Create Group', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF4338CA)))),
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
        color: Colors.black.withValues(alpha:0.4),
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFDBEAFE), width: 3)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('💬 Send Message', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                  const SizedBox(height: 16),
                  const Text('To', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(border: Border.all(color: const Color(0xFFDBEAFE), width: 3), borderRadius: BorderRadius.circular(14)),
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
                  const Text('Message', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF374151))),
                  const SizedBox(height: 6),
                  TextField(
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Type your message here...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDBEAFE), width: 3)),
                      contentPadding: const EdgeInsets.all(14),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _showMessageModal = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE5E7EB), width: 2)), child: const Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280)))),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => setState(() => _showMessageModal = false),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFBFDBFE), width: 2)),
                          child: const Row(children: [
                            Icon(Icons.send, size: 14, color: Color(0xFF1E40AF)),
                            SizedBox(width: 6),
                            Text('Send Message', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E40AF))),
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
        color: Colors.black.withValues(alpha:0.5),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Assign Badge ⭐', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF333333))),
                      GestureDetector(onTap: () => setState(() => _showBadgeModal = null), child: const Icon(Icons.close, color: Color(0xFF6B7280))),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text('Select Rating', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) => GestureDetector(
                      onTap: () => setState(() => _selectedStars = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Icon(
                          i < _selectedStars ? Icons.star : Icons.star_border,
                          color: i < _selectedStars ? const Color(0xFFF59E0B) : const Color(0xFFD1D5DB),
                          size: 40,
                        ),
                      ),
                    )),
                  ),
                  const SizedBox(height: 16),
                  const Text('Add a comment (optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _badgeCommentController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Great job on completing the assignment!',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB), width: 2)),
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
                        color: _selectedStars > 0 ? const Color(0xFFF59E0B) : const Color(0xFFD1D5DB),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Center(child: Text('Assign Badge', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white))),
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
      color: Colors.black.withValues(alpha:0.4),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(40),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Confirm Logout', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
              const SizedBox(height: 8),
              const Text('Are you sure you want to logout? Any unsaved changes will be lost.', style: TextStyle(fontSize: 14, color: Color(0xFF6B7280))),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showLogoutConfirm = false),
                      child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0), width: 2)), child: const Center(child: Text('Cancel', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF333333))))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () { setState(() => _showLogoutConfirm = false); widget.onLogout(); },
                      child: Container(padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(12)), child: const Center(child: Text('Logout', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)))),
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