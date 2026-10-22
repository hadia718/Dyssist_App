import 'package:flutter/material.dart';
import '../../services/child_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/assignments_detail_view.dart';

import '../../theme/themed_colors.dart';
// ─────────────────────────────────────────
// Data model
// ─────────────────────────────────────────
class _Activity {
  final int id;
  final String name, status, date, duration, category;
  final int progress, points;

  const _Activity({
    required this.id,
    required this.name,
    required this.status,
    required this.date,
    required this.duration,
    required this.category,
    required this.progress,
    required this.points,
  });
}

// ─────────────────────────────────────────
// Screen
// ─────────────────────────────────────────
class ActivitiesReportScreen extends StatefulWidget {
  const ActivitiesReportScreen({super.key});

  @override
  State<ActivitiesReportScreen> createState() =>
      _ActivitiesReportScreenState();
}

class _ActivitiesReportScreenState extends State<ActivitiesReportScreen> {
  String _activeTab = 'all'; // all | complete | in-progress | incomplete

  static const _activities = [
    _Activity(
      id: 1,
      name: 'Phonics Training - Letter Sounds',
      status: 'complete',
      progress: 100,
      points: 150,
      date: 'Feb 14, 2026',
      duration: '15 min',
      category: 'Phonics',
    ),
    _Activity(
      id: 2,
      name: 'Reading Comprehension - Story Time',
      status: 'complete',
      progress: 100,
      points: 200,
      date: 'Feb 14, 2026',
      duration: '20 min',
      category: 'Reading',
    ),
    _Activity(
      id: 3,
      name: 'Handwriting Practice - Letter Formation',
      status: 'in-progress',
      progress: 65,
      points: 80,
      date: 'Feb 15, 2026',
      duration: '12 min',
      category: 'Writing',
    ),
    _Activity(
      id: 4,
      name: 'Spelling Challenge - Common Words',
      status: 'complete',
      progress: 100,
      points: 120,
      date: 'Feb 13, 2026',
      duration: '10 min',
      category: 'Spelling',
    ),
    _Activity(
      id: 5,
      name: 'Word Recognition Games',
      status: 'incomplete',
      progress: 0,
      points: 0,
      date: 'Not started',
      duration: '--',
      category: 'Reading',
    ),
    _Activity(
      id: 6,
      name: 'Phonics Games - Blending Sounds',
      status: 'in-progress',
      progress: 40,
      points: 50,
      date: 'Feb 15, 2026',
      duration: '8 min',
      category: 'Phonics',
    ),
    _Activity(
      id: 7,
      name: 'Reading Fluency Assessment',
      status: 'incomplete',
      progress: 0,
      points: 0,
      date: 'Not started',
      duration: '--',
      category: 'Assessment',
    ),
    _Activity(
      id: 8,
      name: 'Letter Tracing Exercise',
      status: 'complete',
      progress: 100,
      points: 100,
      date: 'Feb 12, 2026',
      duration: '18 min',
      category: 'Writing',
    ),
  ];

  List<_Activity> get _filtered {
    if (_activeTab == 'all') return _activities;
    return _activities.where((a) => a.status == _activeTab).toList();
  }

  // ── stats ──
  int get _total => _activities.length;
  int get _complete =>
      _activities.where((a) => a.status == 'complete').length;
  int get _incomplete =>
      _activities.where((a) => a.status == 'incomplete').length;
  int get _inProgress =>
      _activities.where((a) => a.status == 'in-progress').length;
  int get _totalPoints =>
      _activities.fold(0, (sum, a) => sum + a.points);

  // ── helpers ──
  Color _statusBg(String status) {
    switch (status) {
      case 'complete':
        return ThemedColors.bg(const Color(0xFFE6F9F0));
      case 'in-progress':
        return ThemedColors.bg(const Color(0xFFEEF2FF));
      default:
        return ThemedColors.bg(const Color(0xFFF7FAFC));
    }
  }

  Color _statusFg(String status) {
    switch (status) {
      case 'complete':
        return ThemedColors.bg(const Color(0xFF48BB78));
      case 'in-progress':
        return ThemedColors.bg(const Color(0xFF6366F1));
      default:
        return ThemedColors.fg(const Color(0xFF718096));
    }
  }

  Icon _statusIcon(String status) {
    switch (status) {
      case 'complete':
        return Icon(Icons.check_circle,
            color: ThemedColors.fg(const Color(0xFF48BB78)), size: 24);
      case 'in-progress':
        return Icon(Icons.play_circle_filled,
            color: ThemedColors.fg(const Color(0xFF6366F1)), size: 24);
      default:
        return Icon(Icons.access_time,
            color: ThemedColors.fg(const Color(0xFFCBD5E0)), size: 24);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'complete':
        return 'Complete';
      case 'in-progress':
        return 'In Progress';
      default:
        return 'Incomplete';
    }
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF5F1E8)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 24),
              _buildStatsGrid(),
              const SizedBox(height: 24),
              _buildTabBar(),
              const SizedBox(height: 16),
              _buildActivityList(),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.arrow_back,
              color: ThemedColors.fg(const Color(0xFF2D3748)), size: 22),
          label: Text('Back to Dashboard',
              style: TextStyle(
                  color: ThemedColors.fg(const Color(0xFF2D3748)),
                  fontSize: 17,
                  fontWeight: FontWeight.w500)),
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 6)),
        ),
        const SizedBox(height: 16),
        Text('Activities Report',
            style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: ThemedColors.fg(const Color(0xFF2D3748)))),
        const SizedBox(height: 4),
        Text('Complete overview of all learning activities',
            style: TextStyle(
                fontSize: 14, color: ThemedColors.fg(const Color(0xFF718096)))),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AssignmentsDetailView(
                onBack: () => Navigator.pop(context),
                childId: childService.currentChild?['id']?.toString(),
                childName: childService.currentChild?['name']?.toString(),
              ),
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(
                horizontal: 20, vertical: 12),
          ),
          child: Text('View All Assignments',
              style: TextStyle(color: ThemedColors.fg(Colors.white), fontSize: 14)),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────
  // STATS GRID
  // ─────────────────────────────────────────
  Widget _buildStatsGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _statCard('Total Activities',
                '$_total', ThemedColors.bg(Colors.white), ThemedColors.fg(const Color(0xFF2D3748)))),
            const SizedBox(width: 12),
            Expanded(
                child: _statCard('Complete', '$_complete',
                    ThemedColors.bg(const Color(0xFFE6F9F0)), ThemedColors.bg(const Color(0xFF48BB78)))),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
                child: _statCard('Incomplete', '$_incomplete',
                    ThemedColors.bg(const Color(0xFFF7FAFC)), ThemedColors.fg(const Color(0xFF718096)))),
            const SizedBox(width: 12),
            Expanded(
                child: _statCard('In Progress', '$_inProgress',
                    ThemedColors.bg(const Color(0xFFEEF2FF)), ThemedColors.bg(const Color(0xFF6366F1)))),
          ],
        ),
        const SizedBox(height: 12),
        _statCard('Total Points Earned', '$_totalPoints',
            ThemedColors.bg(const Color(0xFFFEF3C7)), ThemedColors.bg(const Color(0xFFF59E0B)),
            fullWidth: true),
      ],
    );
  }

  Widget _statCard(String label, String value, Color bg, Color textColor,
      {bool fullWidth = false}) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12, color: textColor)),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: textColor)),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // TAB BAR
  // ─────────────────────────────────────────
  Widget _buildTabBar() {
    final tabs = [
      ('all', 'All Activities', ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFFEEF2FF))),
      ('complete', 'Complete', ThemedColors.bg(const Color(0xFF48BB78)), ThemedColors.bg(const Color(0xFFE6F9F0))),
      ('in-progress', 'In Progress', ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFFEEF2FF))),
      ('incomplete', 'Incomplete', ThemedColors.fg(const Color(0xFF718096)), ThemedColors.bg(const Color(0xFFF7FAFC))),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tabs.map((tab) {
          final isActive = _activeTab == tab.$1;
          return GestureDetector(
            onTap: () => setState(() => _activeTab = tab.$1),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: isActive ? tab.$4 : Colors.transparent,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                tab.$2,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                  isActive ? FontWeight.w600 : FontWeight.w400,
                  color: isActive ? tab.$3 : ThemedColors.fg(const Color(0xFF718096)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTIVITY LIST
  // ─────────────────────────────────────────
  Widget _buildActivityList() {
    final list = _filtered;

    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(48),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'No activities found in this category',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 17, color: ThemedColors.fg(const Color(0xFF718096))),
        ),
      );
    }

    return Column(
      children: list
          .map((activity) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _activityCard(activity),
      ))
          .toList(),
    );
  }

  Widget _activityCard(_Activity a) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: icon + name + badges
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _statusIcon(a.status),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF2D3748)))),
                    const SizedBox(height: 8),
                    // Status + category badges
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _badge(_statusLabel(a.status),
                            _statusBg(a.status), _statusFg(a.status)),
                        _badge(a.category,
                            ThemedColors.bg(const Color(0xFFF7FAFC)),
                            ThemedColors.fg(const Color(0xFF718096)),
                            outlined: true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Date + duration
                    Text('📅  ${a.date}',
                        style: TextStyle(
                            fontSize: 13,
                            color: ThemedColors.fg(const Color(0xFF718096)))),
                    const SizedBox(height: 4),
                    Text('⏱️  ${a.duration}',
                        style: TextStyle(
                            fontSize: 13,
                            color: ThemedColors.fg(const Color(0xFF718096)))),
                    // Progress bar (not shown for incomplete)
                    if (a.status != 'incomplete') ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment:
                        MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Progress',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: ThemedColors.fg(const Color(0xFF718096)))),
                          Text('${a.progress}%',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: ThemedColors.fg(const Color(0xFF2D3748)))),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: a.progress / 100,
                          minHeight: 8,
                          backgroundColor:
                          ThemedColors.bg(const Color(0xFFE2E8F0)),
                          valueColor:
                          AlwaysStoppedAnimation<Color>(
                              _statusFg(a.status)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Divider + points
          Divider(height: 1, color: ThemedColors.line(const Color(0xFFE2E8F0))),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('⭐', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 6),
              Text('${a.points}',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: ThemedColors.fg(const Color(0xFFF59E0B)))),
              const SizedBox(width: 6),
              Text('points',
                  style: TextStyle(
                      fontSize: 13, color: ThemedColors.fg(const Color(0xFF718096)))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, Color bg, Color fg,
      {bool outlined = false}) {
    return Container(
      padding:
      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : bg,
        borderRadius: BorderRadius.circular(20),
        border: outlined
            ? Border.all(color: ThemedColors.line(const Color(0xFFE2E8F0)))
            : null,
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: fg)),
    );
  }
}