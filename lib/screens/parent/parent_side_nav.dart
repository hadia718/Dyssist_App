import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../app_router.dart';
import '../auth/login_page.dart';
import '../../widgets/parent_display_sheet.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_client.dart';
import '../../services/parent_dashboard_service.dart';
import '../../services/parent_progress_report_service.dart';
import '../../services/parent_profile_service.dart';
import '../../services/child_service.dart';
import '../../theme/themed_colors.dart';
class ParentSideNav extends StatefulWidget {
  const ParentSideNav({super.key});

  @override
  State<ParentSideNav> createState() => _ParentSideNavState();
}

class _ParentSideNavState extends State<ParentSideNav>
    with SingleTickerProviderStateMixin {
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  String _accountName = 'Parent';
  String _accountEmail = '';

  @override
  void initState() {
    super.initState();
    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _slideAnim = Tween<Offset>(
      begin: const Offset(-1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
        parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();
    _loadAccount();
  }


  Future<void> _loadAccount() async {
    final user = authService.currentUser;
    if (user == null) return;
    try {
      final profile = await supabase.from('profiles').select('full_name').eq('id', user.id).maybeSingle();
      if (!mounted) return;
      setState(() {
        _accountName = profile?['full_name']?.toString().trim().isNotEmpty == true
            ? profile!['full_name'].toString()
            : (user.userMetadata?['full_name']?.toString() ?? 'Parent');
        _accountEmail = user.email ?? '';
      });
    } catch (_) {
      if (mounted) setState(() => _accountEmail = user.email ?? '');
    }
  }

  Future<void> _downloadReport() async {
    await _close();
    if (!mounted) return;
    final child = await ParentDashboardService.resolveChild();
    if (!mounted || child == null) return;
    try {
      final saved = await ParentProgressReportService.export(child: child);
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not generate report.')));
      }
    }
  }
  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    await _slideCtrl.reverse();
    if (mounted) Navigator.pop(context);
  }

  void _navigate(String route) {
    _close().then((_) {
      if (mounted) Navigator.pushNamed(context, route);
    });
  }

  Future<void> _logout() async {
    final confirmed = await AppNav.confirm(
      context,
      title: 'Log out?',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log out',
      cancelLabel: 'Stay',
    );
    if (!confirmed || !mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    await _close();
    try {
      await authService.signOut();
    } catch (_) {
      // Still leave the screen and clear local state below.
    }
    ParentProfileService.avatarUrl.value = null;
    childService.clearCurrentChild();
    nav.pushNamedAndRemoveUntil(AppRoutes.auth, (route) => false);
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Backdrop
          GestureDetector(
            onTap: _close,
            child: Container(
              color: ThemedColors.bg(Colors.black).withOpacity(0.30),
            ),
          ),
          // Drawer panel
          SlideTransition(
            position: _slideAnim,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.78,
                constraints: const BoxConstraints(maxWidth: 340),
                height: double.infinity,
                color: ThemedColors.bg(const Color(0xFFF5F1E8)),
                child: SafeArea(
                  child: Column(
                    children: [
                      _buildHeader(),
                      Divider(
                          height: 1, color: ThemedColors.line(const Color(0xFFE2E8F0))),
                      Expanded(child: _buildMenu()),
                      Divider(
                          height: 1, color: ThemedColors.line(const Color(0xFFE2E8F0))),
                      _buildFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFF6366F1)),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text('D',
                  style: TextStyle(
                      color: ThemedColors.fg(Colors.white),
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Dyssist',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: ThemedColors.fg(const Color(0xFF2D3748)))),
          ),
          IconButton(
            icon: Icon(Icons.close,
                color: ThemedColors.fg(const Color(0xFF718096)), size: 26),
            onPressed: _close,
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // MENU
  // ─────────────────────────────────────────
  Widget _buildMenu() {
    final items = [
      const _NavItem(
        id: 'profile',
        label: 'Profile',
        icon: Icons.person_outline,
        route: '/profile',
      ),
      const _NavItem(
        id: 'child',
        label: 'Child Dashboard',
        icon: Icons.people_outline,
        route: '/child/dashboard',
      ),
      const _NavItem(
        id: 'settings',
        label: 'Settings',
        icon: Icons.settings_outlined,
        route: '/settings',
      ),
      const _NavItem(
        id: 'notifications',
        label: 'Notifications',
        icon: Icons.notifications_outlined,
        route: '/notifications',
      ),
      const _NavItem(
        id: 'consultation',
        label: 'Teacher Consultation',
        icon: Icons.message_outlined,
        route: '/teacher/directory',  // ← goes to teacher list first
        highlight: true,
      ),
      const _NavItem(
        id: 'download',
        label: 'Download Report',
        icon: Icons.download_outlined,
        route: '',
      ),
      const _NavItem(
        id: 'display',
        label: 'Display Settings',
        icon: Icons.text_fields_outlined,
        route: '',
      ),
      const _NavItem(
        id: 'logout',
        label: 'Logout',
        icon: Icons.logout,
        route: '',
        isLogout: true,
      ),
    ];

    return ListView.builder(
      padding: const EdgeInsets.symmetric(
          horizontal: 12, vertical: 8),
      itemCount: items.length,
      itemBuilder: (context, i) {
        return _menuTile(items[i]);
      },
    );
  }

  Widget _menuTile(_NavItem item) {
    Color bg = Colors.transparent;
    Color fg = ThemedColors.fg(const Color(0xFF2D3748));
    Color iconColor = ThemedColors.bg(const Color(0xFF6366F1));

    if (item.highlight) {
      bg = ThemedColors.bg(const Color(0xFFEEF2FF));
      fg = ThemedColors.bg(const Color(0xFF6366F1));
    } else if (item.isLogout) {
      bg = ThemedColors.bg(const Color(0xFFFFF5F5));
      fg = ThemedColors.bg(const Color(0xFFE53E3E));
      iconColor = ThemedColors.bg(const Color(0xFFE53E3E));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (item.isLogout) {
              _logout();
            } else if (item.id == 'download') {
              _downloadReport();
            } else if (item.id == 'display') {
              _close().then((_) {
                if (mounted) {
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: Colors.transparent,
                    isScrollControlled: true,
                    builder: (_) => const ParentDisplaySheet(),
                  );
                }
              });

            } else {
              _navigate(item.route);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(item.icon, color: iconColor, size: 24),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(item.label,
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: item.highlight || item.isLogout
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // FOOTER
  // ─────────────────────────────────────────
  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          ValueListenableBuilder<String?>(
            valueListenable: ParentProfileService.avatarUrl,
            builder: (_, url, __) => CircleAvatar(
              radius: 24,
              backgroundColor: ThemedColors.bg(const Color(0xFFE2E8F0)),
              backgroundImage: url != null ? NetworkImage(url) : null,
              child: url == null
                  ? Icon(Icons.person,
                  color: ThemedColors.fg(const Color(0xFF718096)), size: 26)
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_accountName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ThemedColors.fg(const Color(0xFF2D3748)))),
                Text(_accountEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        color: ThemedColors.fg(const Color(0xFF718096)))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────
// Helper model
// ─────────────────────────────────────────
class _NavItem {
  final String id, label, route;
  final IconData icon;
  final bool highlight;
  final bool isLogout;

  const _NavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.route,
    this.highlight = false,
    this.isLogout = false,
  });
}