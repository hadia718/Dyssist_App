import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/parent_profile_service.dart';
import '../services/messaging_service.dart' show initialsOf;
import '../services/supabase_client.dart';

import '../theme/themed_colors.dart';
// AFTER
class Group {
  final String id;
  final String name;
  final int studentCount;
  final Color color;

  const Group({
    required this.id,
    required this.name,
    required this.studentCount,
    required this.color,
  });
}

class TeacherSideNav extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final void Function(String destination) onNavigate;
  final int unreadNotifications;
  // AFTER
  final List<Group> groups;
  final String? selectedClass;
  final void Function(String? classId) onClassSelect;
  final int totalStudents;
  final VoidCallback? onCreateGroup;
  final void Function(String groupId)? onManageGroup;

  const TeacherSideNav({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onNavigate,
    this.unreadNotifications = 0,
    required this.groups,
    required this.selectedClass,
   // AFTER
    required this.onClassSelect,
    required this.totalStudents,
    this.onCreateGroup,
    this.onManageGroup,
  });

  void _handleItemClick(String itemId) {
    onNavigate(itemId);
    onClose();
  }

 // AFTER
  void _handleClassSelect(String? classId) {
    onClassSelect(classId);
    onClose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isOpen) return const SizedBox.shrink();

    final accountItems = [
      {'id': 'profile', 'label': 'Profile', 'icon': Icons.person_outline},
      {'id': 'notifications', 'label': 'Notifications', 'icon': Icons.notifications_outlined},
      {'id': 'settings', 'label': 'Settings', 'icon': Icons.settings_outlined},
    ];

    return Stack(
      children: [
        // Backdrop
        GestureDetector(
          onTap: onClose,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: isOpen ? 1.0 : 0.0,
            child: Container(
              color: ThemedColors.bg(Colors.black).withOpacity(0.3),
            ),
          ),
        ),

        // Side Menu
        Align(
          alignment: Alignment.centerLeft,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            offset: isOpen ? Offset.zero : const Offset(-1, 0),
            child: Container(
              width: 320,
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.8,
              ),
              height: double.infinity,
              color: ThemedColors.bg(Colors.white),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Close Button
                    Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        onTap: onClose,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                          ),
                          child: Icon(Icons.close, size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Teacher Profile Header
                    Center(
                      child: Column(
                        children: [
                          ValueListenableBuilder<String?>(
                            valueListenable: ParentProfileService.avatarUrl,
                            builder: (_, url, __) => Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.3),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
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
                                    style: TextStyle(
                                      color: ThemedColors.fg(Colors.white),
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ValueListenableBuilder<String>(
                            valueListenable: ParentProfileService.displayName,
                            builder: (_, n, __) => Text(
                              n.isEmpty ? 'Teacher' : n,
                              style: TextStyle(
                                color: ThemedColors.fg(const Color(0xFF333333)),
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            supabase.auth.currentUser?.email ?? '',
                            style: TextStyle(
                              color: ThemedColors.fg(const Color(0xFF6B7280)),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Divider
                    Container(height: 2, color: ThemedColors.bg(const Color(0xFFE8EEFF))),

                    const SizedBox(height: 24),

                    // Account Section
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'ACCOUNT',
                        style: TextStyle(
                          color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    ...accountItems.map((item) {
                      final hasBadge = item['id'] == 'notifications' && unreadNotifications > 0;
                      return _NavItem(
                        icon: item['icon'] as IconData,
                        label: item['label'] as String,
                        iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
                        badge: hasBadge ? unreadNotifications : null,
                        onTap: () => _handleItemClick(item['id'] as String),
                      );
                    }),

                    const SizedBox(height: 24),

                    // Divider
                    Container(height: 2, color: ThemedColors.bg(const Color(0xFFE8EEFF))),

                    const SizedBox(height: 24),

                    // Classes Section// AFTER
                    Padding(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'MY CLASSES',
                              style: TextStyle(
                                color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          if (onCreateGroup != null)
                            IconButton(
                              tooltip: 'New group',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.add_circle_outline,
                                  size: 22,
                                  color: ThemedColors.bg(const Color(0xFF6366F1))),
                              onPressed: () {
                                onClose();
                                onCreateGroup!();
                              },
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),

                    // All Classes
                    _ClassItem(
                      icon: Icons.home_outlined,
                      label: 'All Classes',
                      count: totalStudents,
                      iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
                      isSelected: selectedClass == null,
                      onTap: () => _handleClassSelect(null),
                    ),

                    // Class List// AFTER
                    ...groups.map((group) => _ClassItem(
                      icon: Icons.school_outlined,
                      label: group.name,
                      count: group.studentCount,
                      iconColor: group.color,
                      isSelected: selectedClass == group.id,
                      onTap: () => _handleClassSelect(group.id),
                      onMore: onManageGroup == null
                          ? null
                          : () {
                              onClose();
                              onManageGroup!(group.id);
                            },
                    )),
                    if (groups.isEmpty && onCreateGroup != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Text(
                          'No groups yet. Tap + to create one.',
                          style: TextStyle(
                            fontSize: 13,
                            color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                          ),
                        ),
                      ),

                    const SizedBox(height: 24),

                    // Divider
                    Container(height: 2, color: ThemedColors.bg(const Color(0xFFE8EEFF))),

                    const SizedBox(height: 24),

                    // Logout
                    _NavItem(
                      icon: Icons.logout,
                      label: 'Logout',
                      iconColor: ThemedColors.bg(const Color(0xFFEF4444)),
                      labelColor: ThemedColors.bg(const Color(0xFFEF4444)),
                      hoverColor: ThemedColors.bg(const Color(0xFFFEF2F2)),
                      onTap: () => _handleItemClick('logout'),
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

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final Color labelColor;
  final Color hoverColor;
  final int? badge;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.iconColor,
    this.labelColor = const Color(0xFF333333),
    this.hoverColor = const Color(0xFFEEF2FF),
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: hoverColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: labelColor,
                  ),
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFEF4444)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$badge',
                    style: TextStyle(
                      color: ThemedColors.fg(Colors.white),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClassItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color iconColor;// AFTER
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onMore;

  const _ClassItem({
    required this.icon,
    required this.label,
    required this.count,
    required this.iconColor,// AFTER
    required this.isSelected,
    required this.onTap,
    this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? ThemedColors.bg(const Color(0xFFE0E7FF)) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: ThemedColors.bg(const Color(0xFFEEF2FF)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: ThemedColors.fg(const Color(0xFF333333)),
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  color: ThemedColors.fg(const Color(0xFF9CA3AF)),
                  fontWeight: FontWeight.w500,
                ),
              ),// AFTER
              if (isSelected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle, size: 16, color: iconColor),
              ],
              if (onMore != null)
                InkResponse(
                  onTap: onMore,
                  radius: 20,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(Icons.more_horiz,
                        size: 22, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}