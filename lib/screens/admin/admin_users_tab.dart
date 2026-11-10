import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';

import '../../theme/themed_colors.dart';
// ─── Data Models ─────────────────────────────────────────────────────────────

enum UserRole { child, parent, teacher, admin, school }
enum UserStatus { active, flagged, pending, suspended }
enum FilterType { all, children, teachers, parents, schools, flagged }
enum FlagSeverity { low, medium, high }

class FlaggedInteraction {
  final String date;
  final String type;
  final String description;
  final FlagSeverity severity;
  const FlaggedInteraction({required this.date, required this.type, required this.description, required this.severity});
}

class UserStats {
  final int lessonsCompleted;
  final int totalLessons;
  final int accuracyRate;
  final int streakDays;
  const UserStats({required this.lessonsCompleted, required this.totalLessons, required this.accuracyRate, required this.streakDays});
}

class UserData {
  final String id;
  final String dyssistId;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final UserStatus status;
  final String avatar;
  final String? linkedAccount;
  final String? linkedAccountType;
  final int engagementScore;
  final int activityCompletion;
  final int peerAverage;
  final String location;
  final String joinDate;
  final String lastActive;
  final List<FlaggedInteraction> flaggedInteractions;
  final UserStats stats;

  const UserData({
    required this.id, required this.dyssistId, required this.name, required this.email,
    required this.phone, required this.role, required this.status, required this.avatar,
    this.linkedAccount, this.linkedAccountType, required this.engagementScore,
    required this.activityCompletion, required this.peerAverage, required this.location,
    required this.joinDate, required this.lastActive, required this.flaggedInteractions,
    required this.stats,
  });
}

// ─── Mapping real rows to UserData ───────────────────────────────────────────

UserRole _roleFromString(String? r) {
  switch (r) {
    case 'teacher': return UserRole.teacher;
    case 'admin':   return UserRole.admin;
    case 'school':  return UserRole.school;
    default:        return UserRole.parent;
  }
}

String _avatarFor(UserRole role) {
  switch (role) {
    case UserRole.teacher: return '👩‍🏫';
    case UserRole.admin:   return '🛡️';
    case UserRole.school:  return '🏫';
    case UserRole.child:   return '🧒';
    case UserRole.parent:  return '👩';
  }
}

String _dyssistId(UserRole role, String id) {
  const prefix = {
    UserRole.child: 'STU', UserRole.parent: 'PAR', UserRole.teacher: 'TCH',
    UserRole.admin: 'ADM', UserRole.school: 'SCH',
  };
  return 'DYS-${prefix[role]}-${id.substring(0, 4).toUpperCase()}';
}

String _displayName(Map<String, dynamic> p) {
  final n = (p['full_name'] as String?)?.trim() ?? '';
  if (n.isNotEmpty) return n;
  final e = (p['email'] as String?) ?? '';
  return e.contains('@') ? e.split('@').first : 'Unnamed';
}

String _fmtDate(DateTime? t) {
  if (t == null) return '—';
  const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  final l = t.toLocal();
  return '${m[l.month - 1]} ${l.day}, ${l.year}';
}

String _ago(DateTime? t) {
  if (t == null) return 'Never';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} hours ago';
  if (d.inDays < 30) return '${d.inDays} days ago';
  return _fmtDate(t);
}

DateTime? _parseTs(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());

List<UserData> _buildUsers(
    List<Map<String, dynamic>> profiles,
    List<Map<String, dynamic>> children,
    List<Map<String, dynamic>> childStats,
    List<Map<String, dynamic>> childFlags) {
  const noStats = UserStats(lessonsCompleted: 0, totalLessons: 0, accuracyRate: 0, streakDays: 0);

  int toInt(dynamic v) => v == null ? 0 : (v as num).round();

  final statsByChild = <String, Map<String, dynamic>>{};
  final completions = <int>[];
  for (final s in childStats) {
    statsByChild[s['child_id'] as String] = s;
    final t = toInt(s['sessions_total']);
    if (t > 0) completions.add((100 * toInt(s['sessions_completed']) / t).round());
  }
  final peerAvg = completions.isEmpty
      ? 0
      : (completions.reduce((a, b) => a + b) / completions.length).round();

  const sourceLabels = {
    'ran': 'Rapid naming (RAN)',
    'writing': 'Writing sample',
    'assessment': 'Screening assessment',
  };
  final flagsByChild = <String, List<FlaggedInteraction>>{};
  for (final f in childFlags) {
    final sev = toInt(f['severity']);
    (flagsByChild[f['child_id'] as String] ??= []).add(FlaggedInteraction(
      date: _fmtDate(_parseTs(f['flagged_at'])),
      type: '${sourceLabels[f['source']] ?? f['source']}: ${f['risk_level']}',
      description: (f['detail'] as String?) ?? '',
      severity: sev >= 2 ? FlagSeverity.high : FlagSeverity.medium,
    ));
  }
  final nameById = <String, String>{};
  for (final p in profiles) {
    nameById[p['id'] as String] = _displayName(p);
  }
  final kidsByParent = <String, List<String>>{};
  for (final c in children) {
    final pid = c['parent_id'] as String?;
    if (pid != null) (kidsByParent[pid] ??= []).add(c['name'] as String);
  }

  final users = <UserData>[];

  for (final p in profiles) {
    final id = p['id'] as String;
    final role = _roleFromString(p['role'] as String?);
    String? linked;
    String? linkedType;
    if (role == UserRole.parent) {
      final kids = kidsByParent[id] ?? [];
      linked = kids.isEmpty ? null : kids.join(', ');
      linkedType = kids.length == 1 ? '1 Child' : '${kids.length} Children';
    } else if (role == UserRole.teacher) {
      linked = p['school_name'] as String?;
      linkedType = p['class_name'] as String?;
    }
    users.add(UserData(
      id: id,
      dyssistId: _dyssistId(role, id),
      name: _displayName(p),
      email: (p['email'] as String?) ?? '',
      phone: '—',
      role: role,
      status: p['email_confirmed'] == true ? UserStatus.active : UserStatus.pending,
      avatar: _avatarFor(role),
      linkedAccount: linked,
      linkedAccountType: linkedType,
      engagementScore: 0,
      activityCompletion: 0,
      peerAverage: 0,
      location: '—',
      joinDate: _fmtDate(_parseTs(p['created_at'])),
      lastActive: _ago(_parseTs(p['last_sign_in_at'])),
      flaggedInteractions: const [],
      stats: noStats,
    ));
  }

  for (final c in children) {
    final id = c['id'] as String;
    final pid = c['parent_id'] as String?;
    final st = statsByChild[id];
    final total = toInt(st?['sessions_total']);
    final done = toInt(st?['sessions_completed']);
    final activeDays = toInt(st?['active_days_30d']);
    final flags = flagsByChild[id] ?? const <FlaggedInteraction>[];
    final isFlagged = flags.any((f) => f.severity == FlagSeverity.high);
    users.add(UserData(
      id: id,
      dyssistId: _dyssistId(UserRole.child, id),
      name: c['name'] as String,
      email: '—',
      phone: '—',
      role: UserRole.child,
      status: isFlagged ? UserStatus.flagged : UserStatus.active,
      avatar: _avatarFor(UserRole.child),
      linkedAccount: pid == null ? null : nameById[pid],
      linkedAccountType: 'Parent',
      engagementScore: (100 * activeDays / 30).round().clamp(0, 100),
      activityCompletion: total == 0 ? 0 : (100 * done / total).round(),
      peerAverage: peerAvg,
      location: '—',
      joinDate: _fmtDate(_parseTs(c['created_at'])),
      lastActive: st == null ? 'No activity yet' : _ago(_parseTs(st['last_session_at'])),
      flaggedInteractions: flags,
      stats: st == null
          ? noStats
          : UserStats(
        lessonsCompleted: done,
        totalLessons: total,
        accuracyRate: toInt(st['avg_accuracy']),
        streakDays: toInt(st['streak_days']),
      ),
    ));
  }

  return users;
}
// ─── Helpers ──────────────────────────────────────────────────────────────────

Map<String, dynamic> _roleConfig(UserRole role) {
  switch (role) {
    case UserRole.child:   return {'color': ThemedColors.bg(const Color(0xFF6366F1)), 'label': 'Student', 'bg': ThemedColors.bg(const Color(0xFFEEF2FF))};
    case UserRole.parent:  return {'color': ThemedColors.bg(const Color(0xFF8B5CF6)), 'label': 'Parent',  'bg': ThemedColors.bg(const Color(0xFFF3E8FF))};
    case UserRole.teacher: return {'color': ThemedColors.bg(const Color(0xFF10B981)), 'label': 'Teacher', 'bg': ThemedColors.bg(const Color(0xFFD1FAE5))};
    case UserRole.admin:   return {'color': ThemedColors.bg(const Color(0xFFF59E0B)), 'label': 'Admin',   'bg': ThemedColors.bg(const Color(0xFFFEF3C7))};
    case UserRole.school:  return {'color': ThemedColors.bg(const Color(0xFF3B82F6)), 'label': 'School',  'bg': ThemedColors.bg(const Color(0xFFDBEAFE))};
  }
}

Map<String, dynamic> _statusConfig(UserStatus status) {
  switch (status) {
    case UserStatus.active:    return {'color': ThemedColors.bg(const Color(0xFF10B981)), 'label': 'Active'};
    case UserStatus.flagged:   return {'color': ThemedColors.bg(const Color(0xFFEF4444)), 'label': 'Flagged'};
    case UserStatus.pending:   return {'color': ThemedColors.bg(const Color(0xFFF59E0B)), 'label': 'Pending'};
    case UserStatus.suspended: return {'color': ThemedColors.fg(const Color(0xFF6B7280)), 'label': 'Suspended'};
  }
}

Color _engagementColor(int score) {
  if (score >= 80) return ThemedColors.bg(const Color(0xFF10B981));
  if (score >= 50) return ThemedColors.bg(const Color(0xFFF59E0B));
  return ThemedColors.bg(const Color(0xFFEF4444));
}

// ─── Main Widget ──────────────────────────────────────────────────────────────

class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({super.key});

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  String _searchQuery = '';
  FilterType _activeFilter = FilterType.all;
  UserData? _selectedUser;
  String? _actionMenuUser;
  bool _showCreateModal = false;

  List<UserData> _users = [];
  bool _loading = true;
  String? _error;
  String? _statsWarning;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() { _loading = true; _error = null; });
    try {
      String? statsWarning;
      final results = await Future.wait([
        AdminService.listProfiles(),
        AdminService.listChildren(),
        AdminService.childStats().catchError((Object e) {
          statsWarning = e.toString();
          return <Map<String, dynamic>>[];
        }),
        AdminService.childFlags().catchError((Object e) {
          statsWarning = e.toString();
          return <Map<String, dynamic>>[];
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _users = _buildUsers(results[0], results[1], results[2], results[3]);
        _statsWarning = statsWarning;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  List<UserData> get _filteredUsers {
    var result = _users.toList();
    switch (_activeFilter) {
      case FilterType.children: result = result.where((u) => u.role == UserRole.child).toList(); break;
      case FilterType.teachers: result = result.where((u) => u.role == UserRole.teacher).toList(); break;
      case FilterType.parents:  result = result.where((u) => u.role == UserRole.parent).toList(); break;
      case FilterType.schools:  result = result.where((u) => u.role == UserRole.school).toList(); break;
      case FilterType.flagged:  result = result.where((u) => u.status == UserStatus.flagged || u.status == UserStatus.suspended).toList(); break;
      case FilterType.all: break;
    }
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      result = result.where((u) =>
      u.name.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          u.dyssistId.toLowerCase().contains(q) ||
          (u.linkedAccount?.toLowerCase().contains(q) ?? false)
      ).toList();
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          color: ThemedColors.bg(const Color(0xFFF1F3F9)),
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildUserList()),
            ],
          ),
        ),
        if (_selectedUser != null)
          _UserProfileModal(user: _selectedUser!, onClose: () => setState(() => _selectedUser = null)),
        if (_showCreateModal)
          _CreateUserModal(onClose: () => setState(() => _showCreateModal = false)),
      ],
    );
  }

  Widget _buildHeader() {
    final filters = [
      (FilterType.all,      'All Users',          Icons.people_outline),
      (FilterType.children, 'Children',           Icons.person_outline),
      (FilterType.teachers, 'Teachers',           Icons.school_outlined),
      (FilterType.parents,  'Parents',            Icons.family_restroom_outlined),
      (FilterType.schools,  'Schools/B2B',        Icons.business_outlined),
      (FilterType.flagged,  'Flagged/Suspended',  Icons.flag_outlined),
    ];

    return Container(
      color: ThemedColors.bg(const Color(0xFFF1F3F9)),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('👥 User Management Console',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 4),
          Text(
            _loading
                ? 'Loading…'
                : 'Showing ${_filteredUsers.length} of ${_users.length} '
                '(${_users.where((u) => u.role != UserRole.child).length} accounts + '
                '${_users.where((u) => u.role == UserRole.child).length} children)',
            style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
          if (_statsWarning != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Some stats could not be loaded: $_statsWarning',
                style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFFEF4444))),
              ),
            ),
          const SizedBox(height: 12),

          // Search
          Container(
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
              boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x0A000000)), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333))),
              decoration: InputDecoration(
                hintText: 'Search by Name, Email, or School...',
                hintStyle: TextStyle(color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                prefixIcon: Icon(Icons.search, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Filter chips + Create button
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...filters.map((f) {
                  final isActive = _activeFilter == f.$1;
                  return GestureDetector(
                    onTap: () => setState(() => _activeFilter = f.$1),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isActive ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.bg(Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: isActive ? null : Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                        boxShadow: isActive ? [BoxShadow(color: ThemedColors.bg(const Color(0x4D6366F1)), blurRadius: 12, offset: const Offset(0, 4))] : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(f.$3, size: 16, color: isActive ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333))),
                          const SizedBox(width: 6),
                          Text(f.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isActive ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333)))),
                        ],
                      ),
                    ),
                  );
                }),
                GestureDetector(
                  onTap: () => setState(() => _showCreateModal = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFF10B981)),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x4D10B981)), blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 16, color: ThemedColors.fg(Colors.white)),
                        const SizedBox(width: 6),
                        Text('Create New User', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildUserList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Could not load users',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
          TextButton(onPressed: _loadUsers, child: const Text('Retry')),
        ]),
      );
    }
    final users = _filteredUsers;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Container(
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 16, offset: const Offset(0, 4))],
        ),
        child: users.isEmpty
            ? Center(
          child: Padding(
            padding: const EdgeInsets.all(48),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.people_outline, size: 64, color: ThemedColors.fg(const Color(0xFFD1D5DB))),
              const SizedBox(height: 12),
              Text('No users found', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              const SizedBox(height: 6),
              Text('Try adjusting your filters or search query', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
            ]),
          ),
        )
            : ListView.separated(
          itemCount: users.length,
          separatorBuilder: (_, __) => Divider(height: 1, color: ThemedColors.line(const Color(0xFFF3F4F6))),
          itemBuilder: (context, index) => _UserRow(
            user: users[index],
            showMenu: _actionMenuUser == users[index].id,
            onRowTap: () => setState(() => _selectedUser = users[index]),
            onMenuTap: () => setState(() => _actionMenuUser = _actionMenuUser == users[index].id ? null : users[index].id),
            onCloseMenu: () => setState(() => _actionMenuUser = null),
          ),
        ),
      ),
    );
  }
}

// ─── User Row ─────────────────────────────────────────────────────────────────

class _UserRow extends StatelessWidget {
  final UserData user;
  final bool showMenu;
  final VoidCallback onRowTap;
  final VoidCallback onMenuTap;
  final VoidCallback onCloseMenu;

  const _UserRow({required this.user, required this.showMenu, required this.onRowTap, required this.onMenuTap, required this.onCloseMenu});

  @override
  Widget build(BuildContext context) {
    final role = _roleConfig(user.role);
    final status = _statusConfig(user.status);

    return GestureDetector(
      onTap: onRowTap,
      child: Container(
        color: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // Avatar
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(color: role['bg'] as Color, shape: BoxShape.circle,
                    border: Border.all(color: ThemedColors.line(Colors.white), width: 3),
                    boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x1A000000)), blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  child: Center(child: Text(user.avatar, style: const TextStyle(fontSize: 22))),
                ),
                Positioned(
                  bottom: -2, right: -2,
                  child: Container(
                    width: 16, height: 16,
                    decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), shape: BoxShape.circle,
                        border: Border.all(color: status['color'] as Color, width: 2)),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(child: Text(user.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))), overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: role['bg'] as Color, borderRadius: BorderRadius.circular(4)),
                      child: Text(role['label'] as String, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: role['color'] as Color)),
                    ),
                  ]),
                  const SizedBox(height: 2),
                  Text(user.dyssistId, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)), fontFamily: 'monospace')),
                  if (user.linkedAccount != null) ...[
                    const SizedBox(height: 2),
                    Text(user.linkedAccount!, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF333333))), overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),

            // Engagement bar (children only; hidden on narrow)
            if (user.role == UserRole.child && MediaQuery.of(context).size.width > 400) ...[
              const SizedBox(width: 12),
              SizedBox(
                width: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${user.engagementScore}%',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _engagementColor(user.engagementScore))),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: user.engagementScore / 100,
                        minHeight: 6,
                        backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
                        valueColor: AlwaysStoppedAnimation(_engagementColor(user.engagementScore)),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Menu
            const SizedBox(width: 8),
            _ActionMenu(
              show: showMenu,
              onMenuTap: onMenuTap,
              onCloseMenu: onCloseMenu,
              onOpenProfile: onRowTap,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Action Menu ──────────────────────────────────────────────────────────────

class _ActionMenu extends StatelessWidget {
  final bool show;
  final VoidCallback onMenuTap;
  final VoidCallback onCloseMenu;
  final VoidCallback onOpenProfile;

  const _ActionMenu({required this.show, required this.onMenuTap, required this.onCloseMenu, required this.onOpenProfile});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onMenuTap,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
            child: Icon(Icons.more_vert, size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
        ),
        if (show)
          Positioned(
            right: 0, top: 32,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 200,
                decoration: BoxDecoration(
                  color: ThemedColors.bg(Colors.white),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _menuItem(Icons.person_outline, 'Open Full Profile', ThemedColors.fg(const Color(0xFF333333)), () { onCloseMenu(); onOpenProfile(); }),
                    _menuItem(Icons.lock_outline, 'Reset Password', ThemedColors.fg(const Color(0xFF333333)), onCloseMenu),
                    _menuItem(Icons.person_off_outlined, 'Suspend User', ThemedColors.bg(const Color(0xFFEF4444)), onCloseMenu),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _menuItem(IconData icon, String label, Color color, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
        ),
      ]),
    ),
  );
}

// ─── User Profile Modal ───────────────────────────────────────────────────────

class _UserProfileModal extends StatelessWidget {
  final UserData user;
  final VoidCallback onClose;

  const _UserProfileModal({required this.user, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final role = _roleConfig(user.role);

    return Stack(
      children: [
        GestureDetector(onTap: onClose, child: Container(color: ThemedColors.bg(Colors.black54))),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              borderRadius: BorderRadius.circular(24),
              color: ThemedColors.bg(Colors.white),
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFF3F4F6)), width: 2)),
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('User Profile: ${user.name}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                            Text(user.dyssistId, style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                          ],
                        )),
                        GestureDetector(
                          onTap: onClose,
                          child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(8)),
                              child: Icon(Icons.close, size: 20, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          // Profile card
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                            ),
                            child: Column(children: [
                              Container(
                                width: 90, height: 90,
                                decoration: BoxDecoration(color: role['bg'] as Color, shape: BoxShape.circle,
                                  border: Border.all(color: ThemedColors.line(Colors.white), width: 4),
                                  boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x1A000000)), blurRadius: 16, offset: const Offset(0, 4))],
                                ),
                                child: Center(child: Text(user.avatar, style: const TextStyle(fontSize: 40))),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                decoration: BoxDecoration(color: role['bg'] as Color, borderRadius: BorderRadius.circular(12)),
                                child: Text(role['label'] as String, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: role['color'] as Color)),
                              ),
                              const SizedBox(height: 16),
                              _infoRow(Icons.email_outlined, 'Email', user.email),
                              _infoRow(Icons.phone_outlined, 'Phone', user.phone),
                              _infoRow(Icons.location_on_outlined, 'Location', user.location),
                              _infoRow(Icons.calendar_today_outlined, 'Joined', user.joinDate),
                              _infoRow(Icons.access_time_outlined, 'Last Active', user.lastActive),
                              if (user.role == UserRole.child) ...[
                                const SizedBox(height: 16),
                                Row(children: [
                                  Expanded(child: _statCard('Lessons', '${user.stats.lessonsCompleted}/${user.stats.totalLessons}')),
                                  const SizedBox(width: 8),
                                  Expanded(child: _statCard('Accuracy', '${user.stats.accuracyRate}%')),
                                ]),
                                const SizedBox(height: 8),
                                Row(children: [
                                  Expanded(child: _statCard('Streak', '${user.stats.streakDays} days')),
                                  const SizedBox(width: 8),
                                  Expanded(child: _statCard('Score', '${user.engagementScore}%')),
                                ]),
                              ],
                            ]),
                          ),
                          const SizedBox(height: 16),

                        // Activity bar chart (children only)
                        if (user.role == UserRole.child) ...[
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(Colors.white),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('📊 Activity Completion vs Peer Average',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                                const SizedBox(height: 16),
                                _HorizontalBarChart(
                                  userValue: user.activityCompletion,
                                  peerValue: user.peerAverage,
                                  userName: user.name,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                          // Flagged interactions
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(Colors.white),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Icon(Icons.warning_amber_outlined, size: 20, color: ThemedColors.fg(const Color(0xFFEF4444))),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text('Screening Flags', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                                  ),
                                ]),
                                const SizedBox(height: 12),
                                if (user.flaggedInteractions.isEmpty)
                                  Center(child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 20),
                                    child: Column(children: [
                                      Icon(Icons.shield_outlined, size: 48, color: ThemedColors.fg(const Color(0xFF10B981))),
                                      const SizedBox(height: 8),
                                      Text('No elevated screening results', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF10B981)))),
                                      Text('No moderate or high-risk screening on record', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                                    ]),
                                  ))
                                else
                                  ...user.flaggedInteractions.map((f) => _FlagCard(flag: f)),
                              ],
                            ),
                          ),

                          if (user.linkedAccount != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: ThemedColors.bg(const Color(0xFFF0F9FF)),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: ThemedColors.line(const Color(0xFFBAE6FD)), width: 2),
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('🔗 Linked Account', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                                    const SizedBox(height: 4),
                                    Text(user.linkedAccountType ?? '', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                                    Text(user.linkedAccount!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                                  ])),
                                  ElevatedButton(
                                    onPressed: () {},
                                    style: ElevatedButton.styleFrom(backgroundColor: ThemedColors.bg(const Color(0xFF3B82F6)), foregroundColor: ThemedColors.fg(Colors.white), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                                    child: const Text('View Account', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // Footer
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                      border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.message_outlined, size: 20),
                        label: const Text('Initiate Audit / Message User', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                          foregroundColor: ThemedColors.fg(Colors.white),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [
      Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEEF2FF)), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: ThemedColors.fg(const Color(0xFF6366F1)))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))), overflow: TextOverflow.ellipsis),
      ])),
    ]),
  );

  Widget _statCard(String label, String value) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: ThemedColors.bg(Colors.white), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
    child: Column(children: [
      Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF6366F1)))),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
    ]),
  );
}

// ─── Flag Card ────────────────────────────────────────────────────────────────

class _FlagCard extends StatelessWidget {
  final FlaggedInteraction flag;
  const _FlagCard({required this.flag});

  @override
  Widget build(BuildContext context) {
    Color bg, border, textColor;
    switch (flag.severity) {
      case FlagSeverity.high:
        bg = ThemedColors.bg(const Color(0xFFFEE2E2)); border = ThemedColors.bg(const Color(0xFFFCA5A5)); textColor = ThemedColors.bg(const Color(0xFFDC2626)); break;
      case FlagSeverity.medium:
        bg = ThemedColors.bg(const Color(0xFFFED7AA)); border = ThemedColors.bg(const Color(0xFFFDBA74)); textColor = ThemedColors.bg(const Color(0xFFC2410C)); break;
      case FlagSeverity.low:
        bg = ThemedColors.bg(const Color(0xFFFEF3C7)); border = ThemedColors.bg(const Color(0xFFFCD34D)); textColor = ThemedColors.bg(const Color(0xFFD97706)); break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: border, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Text(flag.type, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textColor))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: textColor, borderRadius: BorderRadius.circular(4)),
            child: Text(flag.severity.name.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
          ),
        ]),
        const SizedBox(height: 6),
        Text(flag.description, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF333333)))),
        const SizedBox(height: 4),
        Text(flag.date, style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
      ]),
    );
  }
}

// ─── Horizontal Bar Chart (CustomPainter) ────────────────────────────────────

class _HorizontalBarChart extends StatelessWidget {
  final int userValue;
  final int peerValue;
  final String userName;
  const _HorizontalBarChart({required this.userValue, required this.peerValue, required this.userName});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _bar(userName, userValue, ThemedColors.bg(const Color(0xFF6366F1))),
      const SizedBox(height: 10),
      _bar('Peer Average', peerValue, ThemedColors.bg(const Color(0xFFD1D5DB))),
    ]);
  }

  Widget _bar(String label, int value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        ),
        Text('$value%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: value / 100,
          minHeight: 28,
          backgroundColor: ThemedColors.bg(const Color(0xFFF3F4F6)),
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    ],
  );
}

// ─── Create User Modal ────────────────────────────────────────────────────────

class _CreateUserModal extends StatelessWidget {
  final VoidCallback onClose;
  const _CreateUserModal({required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(onTap: onClose, child: Container(color: ThemedColors.bg(Colors.black54))),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              borderRadius: BorderRadius.circular(24),
              color: ThemedColors.bg(Colors.white),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(
                        child: Text('Create New User', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                      ),
                      GestureDetector(onTap: onClose, child: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ]),
                    const SizedBox(height: 32),
                    Text('User creation form would go here...', style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280))), textAlign: TextAlign.center),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: onClose,
                        style: ElevatedButton.styleFrom(backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)), foregroundColor: ThemedColors.fg(Colors.white), elevation: 0, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: const Text('Create User', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}