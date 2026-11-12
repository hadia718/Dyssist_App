import 'package:flutter/material.dart';
import '../app_router.dart';
import '../services/child_service.dart';
import '../widgets/audio_settings_sheet.dart';
import '../widgets/display_text_sheet.dart';


import '../theme/themed_colors.dart';
class ChildSideNav extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final String currentView;
  final Function(String) onNavigate;
  final VoidCallback onLogout;
  final String userName;
  final int level;
  final int points;
  final int streak;
  final bool permanent;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;
  final VoidCallback? onSwitchToParentDashboard;
  final VoidCallback? onOpenAIChat;

  const ChildSideNav({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.currentView,
    required this.onNavigate,
    required this.onLogout,
    this.userName = 'Alex',
    this.level = 5,
    this.points = 1250,
    this.streak = 5,
    this.permanent = false,
    this.isCollapsed = false,
    this.onToggleCollapse,
    this.onSwitchToParentDashboard,
    this.onOpenAIChat,
  });

  @override
  State<ChildSideNav> createState() => _ChildSideNavState();
}

class _ChildSideNavState extends State<ChildSideNav>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(-1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));

    if (widget.isOpen || widget.permanent) _animController.forward();
  }

  @override
  void didUpdateWidget(ChildSideNav old) {
    super.didUpdateWidget(old);
    if (widget.isOpen && !old.isOpen) _animController.forward();
    if (!widget.isOpen && old.isOpen) _animController.reverse();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  bool _isActive(String view) => widget.currentView == view;

  /// The Display sheet is drawn over the current screen, so it must be
  /// pushed as a see-through route (a normal page route shows black behind).
  void _openDisplaySheet() {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      pageBuilder: (ctx, _, __) =>
          DisplayTextSheet(onBack: () => Navigator.pop(ctx)),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ));
  }

  void _handleNavigate(String view) {
    if (!widget.permanent) widget.onClose();
    switch (view) {
      case 'assessment':
        Navigator.pushNamed(context, AppRoutes.assessmentHub);
        break;
      case 'tools':
        Navigator.pushNamed(context, '/assistive-tools');
        break;
      case 'audio':
        Navigator.push(context, MaterialPageRoute(
          builder: (ctx) => AudioSettingsSheet(onBack: () => Navigator.pop(ctx)),
        ));
        break;
      case 'display':
        _openDisplaySheet();
        break;
      default:
        widget.onNavigate(view);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.permanent) {
      return widget.isCollapsed ? _buildCollapsed() : _buildExpanded();
    }
    return _buildMobileDrawer();
  }

  // ─── COLLAPSED (icon-only) ───────────────────────────────
  Widget _buildCollapsed() {
    return Container(
      color: ThemedColors.bg(Colors.white),
      child: Column(
        children: [
          // Toggle button
          Container(
            height: 64,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            alignment: Alignment.center,
            child: IconButton(
              onPressed: widget.onToggleCollapse,
              icon: Icon(Icons.chevron_right, color: ThemedColors.fg(const Color(0xFF8B5CF6)), size: 24),
            ),
          ),

          // Avatar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            child: CircleAvatar(
              radius: 24,
              backgroundColor: ThemedColors.bg(const Color(0xFFD6F8E8)),
              child: Text(
                _getAvatarEmoji(childService.currentChild?['avatar'] ?? 'dino'),
                style: const TextStyle(fontSize: 28),
              ),
            ),
          ),

          // Icons
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _iconOnly(Icons.assignment, 'assessment', 'Assessment'),
                  const Divider(indent: 16, endIndent: 16),
                  _iconOnly(Icons.text_fields, 'display', 'Display & Text'),
                  _iconOnly(Icons.volume_up, 'audio', 'Audio & Voice'),
                  _iconOnly(Icons.settings, 'tools', 'My Toolbox'),
                  _iconOnly(Icons.chat_bubble_outline, 'help', 'Need Help?'),
                ],
              ),
            ),
          ),

          // Logout
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            child: IconButton(
              onPressed: widget.onLogout,
              icon: Icon(Icons.logout, color: ThemedColors.fg(const Color(0xFFE53E3E))),
              tooltip: 'Logout',
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconOnly(IconData icon, String view, String tooltip) {
    final isActive = _isActive(view);
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () => _handleNavigate(view),
        child: Container(
          width: 48,
          height: 48,
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: isActive ? ThemedColors.bg(const Color(0xFFEEF2FF)) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 24,
            color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF8B5CF6)),
          ),
        ),
      ),
    );
  }

  // ─── EXPANDED (full sidebar) ─────────────────────────────
  Widget _buildExpanded() {
    return Container(
      color: ThemedColors.bg(Colors.white),
      child: Column(
        children: [
          // Header
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6)), ThemedColors.bg(const Color(0xFFEC4899))],
                  ).createShader(bounds),
                  child: Text(
                    'Dyssist',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white)),
                  ),
                ),
                IconButton(
                  onPressed: widget.onToggleCollapse,
                  icon: Icon(Icons.chevron_left, color: ThemedColors.fg(const Color(0xFF8B5CF6))),
                ),
              ],
            ),
          ),

          // Profile section
          _buildProfileSection(),

          // Nav items
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _menuItem(Icons.assignment, 'Assessment Time', 'assessment'),
                  _divider('⚙️ SETTINGS & PREFERENCES'),
                  _menuItem(Icons.text_fields, 'Aa Display & Text', 'display', onTap: () {
                    if (!widget.permanent) widget.onClose();
                    _openDisplaySheet();
                  }),
                  _menuItem(Icons.volume_up, '🔊 Audio & Voice', 'audio', onTap: () {
                    if (!widget.permanent) widget.onClose();
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => AudioSettingsSheet(onBack: () => Navigator.pop(context)),
                    ));
                  }),
                  _menuItem(Icons.settings, '🛠️ My Toolbox', 'tools'),
                  _divider(),
                  _menuItemCustom(
                    Icons.chat_bubble_outline,
                    'Need Help?',
                    'Ask AI Assistant',
                        () {
                      if (widget.onOpenAIChat != null) {
                        widget.onOpenAIChat!();
                      } else {
                        _handleNavigate('help');
                      }
                    },
                  ),
                  _divider(),
                  _menuItem(Icons.logout, 'Logout', '', onTap: widget.onLogout, iconColor: ThemedColors.bg(const Color(0xFFE53E3E))),
                ],
              ),
            ),
          ),

          // Footer
          Container(
            height: 64,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFF9FAFB)),
              border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
            ),
            alignment: Alignment.center,
            child: Text('Dyssist v1.0.0', style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
          ),
        ],
      ),
    );
  }

  // ─── MOBILE DRAWER ───────────────────────────────────────
  Widget _buildMobileDrawer() {
    if (!widget.isOpen) return const SizedBox.shrink();
    return Stack(
      children: [
        // Scrim
        GestureDetector(
          onTap: widget.onClose,
          child: Container(color: ThemedColors.bg(Colors.black).withOpacity(0.4)),
        ),

        // Drawer
        SlideTransition(
          position: _slideAnim,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 280,
              height: double.infinity,
              color: ThemedColors.bg(Colors.white),
              child: Column(
                children: [
                  // Header with profile
                  _buildMobileHeader(),

                  // Nav items
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _menuItem(Icons.assignment, 'Assessment Time', 'assessment'),
                          _divider('⚙️ SETTINGS & PREFERENCES'),
                          _menuItem(Icons.text_fields, 'Aa Display & Text', 'display'),
                          _menuItem(Icons.volume_up, '🔊 Audio & Voice', 'audio'),
                          _menuItem(Icons.settings, '🛠️ My Toolbox', 'tools'),
                          _divider(),
                          _menuItemCustom(
                            Icons.chat_bubble_outline,
                            'Need Help?',
                            'Ask AI Assistant',
                                () {
                              if (widget.onOpenAIChat != null) {
                                widget.onOpenAIChat!();
                              } else {
                                _handleNavigate('help');
                              }
                            },
                          ),
                          _divider(),
                          _menuItem(Icons.logout, 'Logout', '', onTap: widget.onLogout, iconColor: ThemedColors.bg(const Color(0xFFE53E3E))),
                        ],
                      ),
                    ),
                  ),

                  // Footer
                  Container(
                    height: 80,
                    decoration: BoxDecoration(
                      color: ThemedColors.bg(const Color(0xFFF9FAFB)),
                      border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('About Dyssist', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                        const SizedBox(height: 4),
                        Text('Version 1.0.0', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
                      ],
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

  Widget _buildMobileHeader() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ThemedColors.bg(const Color(0xFFF3E8FF)), ThemedColors.bg(const Color(0xFFDBEAFE))],
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFD6F8E8)),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              _getAvatarEmoji(childService.currentChild?['avatar'] ?? 'dino'),
              style: const TextStyle(fontSize: 32),
            ),
          ),
          const SizedBox(height: 4),
          Text(widget.userName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF1E293B)))),
          const SizedBox(height: 2),
          Text('Level ${widget.level} Explorer', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF64748B)))),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _badge('🔥 ${widget.streak} Days', ThemedColors.bg(const Color(0xFFFEF3F2)), ThemedColors.bg(const Color(0xFFF97316))),
              const SizedBox(width: 8),
              _badge('⭐ ${widget.points}', ThemedColors.bg(const Color(0xFFFEF9C3)), ThemedColors.bg(const Color(0xFFCA8A04))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ThemedColors.bg(const Color(0xFFF3E8FF)), ThemedColors.bg(const Color(0xFFDBEAFE))],
        ),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFD6F8E8)),
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.25), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            alignment: Alignment.center,
            child: Text(
              _getAvatarEmoji(childService.currentChild?['avatar'] ?? 'dino'),
              style: const TextStyle(fontSize: 38),
            ),
          ),
          const SizedBox(height: 8),
          Text(widget.userName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF1E293B)))),
          const SizedBox(height: 2),
          Text('Level ${widget.level} Explorer', style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF64748B)))),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _badge('🔥 ${widget.streak}', ThemedColors.bg(const Color(0xFFFEF3F2)), ThemedColors.bg(const Color(0xFFF97316))),
              const SizedBox(width: 8),
              _badge('⭐ ${widget.points}', ThemedColors.bg(const Color(0xFFFEF9C3)), ThemedColors.bg(const Color(0xFFCA8A04))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color bg, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: textColor.withOpacity(0.5)),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor)),
    );
  }

  String _getAvatarEmoji(String? avatarId) {
    const emojis = {
      'dino': '🦕',
      'robot': '🤖',
      'cat': '🐱',
      'rocket': '🚀',
    };
    return emojis[avatarId] ?? '🦕';
  }

  Widget _menuItem(
      IconData icon,
      String label,
      String view, {
        VoidCallback? onTap,
        Color iconColor = const Color(0xFF8B5CF6),
      }) {
    final isActive = view.isNotEmpty && _isActive(view);
    return GestureDetector(
      onTap: onTap ?? () => _handleNavigate(view),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isActive ? ThemedColors.bg(const Color(0xFFEEF2FF)) : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: isActive ? ThemedColors.line(const Color(0xFF6366F1)) : Colors.transparent,
              width: 4,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 24, color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  Widget _menuItemCustom(IconData icon, String label, String subtitle, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Icon(icon, size: 24, color: ThemedColors.fg(const Color(0xFF8B5CF6))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
          ],
        ),
      ),
    );
  }

  Widget _divider([String? label]) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                label,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF9CA3AF)), letterSpacing: 0.5),
              ),
            ),
          Divider(height: 1, color: ThemedColors.line(const Color(0xFFE5E7EB))),
        ],
      ),
    );
  }
}