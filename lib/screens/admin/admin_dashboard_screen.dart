import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import '../../theme/app_theme.dart';
import 'admin_users_tab.dart';
import 'admin_ai_tab.dart';
import '../../screens/shared/settings_screen.dart';
import '../../services/admin_service.dart';
import 'admin_content_review_tab.dart';

import '../../theme/themed_colors.dart';
import '../../widgets/system_alerts_panel.dart';
// ─── Data Models ────────────────────────────────────────────────────────────


class DemographicItem {
  final String name;
  final int value;
  final Color color;
  final int percentage;
  const DemographicItem({required this.name, required this.value, required this.color, required this.percentage});
}



// ─── Main Screen ─────────────────────────────────────────────────────────────

class AdminDashboardScreen extends StatefulWidget {
  final VoidCallback onLogout;

  const AdminDashboardScreen({super.key, required this.onLogout});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _isMobileMenuOpen = false;
  String _currentView = 'dashboard';
  String _selectedTimeframe = 'last7days';
  String _adminName = '';




  Map<String, dynamic>? _overview;
  bool _overviewLoading = true;
  String? _overviewError;

  // Maps the dropdown choice to a number of days for admin_overview(p_days)
  static const Map<String, int> _timeframeDays = {
    'today': 1,
    'last7days': 7,
    'last30days': 30,
    'all': 36500,
  };

  @override
  void initState() {
    super.initState();
    _verifyAdmin();
    _loadOverview();
    _loadAdminName();
  }

  Future<void> _loadAdminName() async {
    try {
      final n = await AdminService.myName();
      if (mounted) setState(() => _adminName = n);
    } catch (_) {}
  }

  Future<void> _loadOverview() async {
    setState(() {
      _overviewLoading = true;
      _overviewError = null;
    });
    try {
      final days = _timeframeDays[_selectedTimeframe] ?? 7;
      final res = await AdminService.overview(days: days);
      if (!mounted) return;
      setState(() {
        _overview = res;
        _overviewLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _overviewError = 'Could not load dashboard data.';
        _overviewLoading = false;
      });
    }
  }

  Future<void> _verifyAdmin() async {
    bool ok = false;
    try {
      ok = await AdminService.isAdmin();
    } catch (_) {}
    if (!ok && mounted) widget.onLogout();
  }



  Future<void> _confirmLogout() async {
    final ok = await AppNav.confirm(
      context,
      title: 'Log out?',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log out',
      cancelLabel: 'Stay',
    );
    if (ok && mounted) widget.onLogout();
  }

  Future<void> _handleSystemBack() async {
    if (_isMobileMenuOpen) {
      setState(() => _isMobileMenuOpen = false);
      return;
    }
    if (_currentView != 'dashboard') {
      setState(() => _currentView = 'dashboard');
      return;
    }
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
    final isMobile = MediaQuery.of(context).size.width < 600;

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF1F3F9)),
      body: Stack(
        children: [
          if (isMobile)
            _buildMobileLayout(context)
          else
            _buildDesktopLayout(context),

          // Mobile overlay backdrop
          if (isMobile && _isMobileMenuOpen)
            GestureDetector(
              onTap: () => setState(() => _isMobileMenuOpen = false),
              child: Container(color: ThemedColors.bg(Colors.black54)),
            ),

          // Mobile slide-in drawer
          if (isMobile)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              left: _isMobileMenuOpen ? 0 : -300,
              top: 0,
              bottom: 0,
              width: 280,
              child: Material(
                elevation: 8,
                child: _SidebarContent(
                  currentView: _currentView,
                  onNavigate: (v) => setState(() {
                    _currentView = v;
                    _isMobileMenuOpen = false;
                  }),
                  onLogout: _confirmLogout,
                ),
              ),
            ),


        ],
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    return Column(
      children: [
        _MobileHeader(
          name: _adminName,
          isMobileMenuOpen: _isMobileMenuOpen,
          onMenuTap: () => setState(() => _isMobileMenuOpen = !_isMobileMenuOpen),
        ),
        Expanded(
          child: _buildContent(isMobile: true),
        ),
      ],
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 256,
          child: Container(
            decoration: BoxDecoration(
              color: ThemedColors.bg(Colors.white),
              border: Border(right: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)))),
            ),
            child: _SidebarContent(
              currentView: _currentView,
              onNavigate: (v) => setState(() => _currentView = v),
              onLogout: _confirmLogout,
            ),
          ),
        ),
        Expanded(
          child: _buildContent(isMobile: false),
        ),
      ],
    );
  }

  Widget _buildContent({required bool isMobile}) {
    if (_currentView == 'user-management') return const AdminUsersTab();
    if (_currentView == 'system-health') return const AdminAIModelsTab();
    if (_currentView == 'content-review') return const AdminContentReviewTab();
    if (_currentView == 'settings') return SettingsScreen(
      onBack: () => setState(() => _currentView = 'dashboard'),
      role: 'admin',
    );
    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 32),
      child: _DashboardContent(
        overview: _overview,
        overviewLoading: _overviewLoading,
        overviewError: _overviewError,
        onRetry: _loadOverview,
        adminName: _adminName,
        selectedTimeframe: _selectedTimeframe,
        onTimeframeChanged: (v) {
          setState(() => _selectedTimeframe = v);
          _loadOverview();
        },
        isMobile: isMobile,
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return 'A';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

// ─── Mobile Header ───

class _MobileHeader extends StatelessWidget {
  final String name;
  final bool isMobileMenuOpen;
  final VoidCallback onMenuTap;

  const _MobileHeader({required this.name, required this.isMobileMenuOpen, required this.onMenuTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)))),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x0D000000)), blurRadius: 3, offset: const Offset(0, 1))],
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GestureDetector(
              onTap: onMenuTap,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
                child: Icon(
                  isMobileMenuOpen ? Icons.close : Icons.menu,
                  color: ThemedColors.fg(const Color(0xFF6366F1)),
                ),
              ),
            ),
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
              ).createShader(bounds),
              child: Text(
                'Admin Center',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white)),
              ),
            ),
            CircleAvatar(
              radius: 18,
              backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
              child: Text(_initials(name), style: TextStyle(color: ThemedColors.fg(Colors.white), fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Sidebar ─────────────────────────────────────────────────────────────────

class _SidebarContent extends StatelessWidget {
  final String currentView;
  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;

  const _SidebarContent({required this.currentView, required this.onNavigate, required this.onLogout});

  static const _menuItems = [
    {'id': 'dashboard', 'label': 'Dashboard', 'icon': Icons.dashboard_outlined},
    {'id': 'content-review', 'label': 'Content Review', 'icon': Icons.fact_check_outlined},
    {'id': 'system-health', 'label': 'Learning Insights', 'icon': Icons.insights_outlined},
    {'id': 'user-management', 'label': 'User Management', 'icon': Icons.people_outline},
    {'id': 'settings', 'label': 'Settings', 'icon': Icons.settings_outlined},
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SafeArea(
          bottom: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [ThemedColors.bg(const Color(0xFFF3F4F6)), ThemedColors.bg(const Color(0xFFE5E7EB))]),
              border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)))),
            ),
            child: Column(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
                  ).createShader(bounds),
                  child: Text(
                    'Dyssist',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white)),
                  ),
                ),
                const SizedBox(height: 4),
                Text('Admin Command Center', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: _menuItems.map((item) {
                final isActive = currentView == item['id'];
                return GestureDetector(
                  onTap: () => onNavigate(item['id'] as String),
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isActive ? ThemedColors.bg(const Color(0xFFEEF2FF)) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(item['icon'] as IconData, size: 20, color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF6B7280))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item['label'] as String,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                              color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF333333)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
            border: Border(top: BorderSide(color: ThemedColors.line(const Color(0xFFE2E8F0)))),
          ),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onLogout,
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemedColors.bg(const Color(0xFFFEE2E2)),
                foregroundColor: ThemedColors.bg(const Color(0xFFDC2626)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Logout', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Dashboard Content ───────────────────────────────────────────────────────

class _DashboardContent extends StatelessWidget {
  final Map<String, dynamic>? overview;
  final bool overviewLoading;
  final String? overviewError;
  final VoidCallback onRetry;
  final String adminName;
  final String selectedTimeframe;
  final ValueChanged<String> onTimeframeChanged;
  final bool isMobile;

  const _DashboardContent({
    required this.overview,
    required this.overviewLoading,
    required this.overviewError,
    required this.onRetry,
    required this.adminName,
    required this.selectedTimeframe,
    required this.onTimeframeChanged,
    required this.isMobile,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          children: [
            Expanded(
              child: Text(
                adminName.isEmpty ? 'Welcome' : 'Welcome, $adminName',
                style: TextStyle(fontSize: isMobile ? 20 : 28, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333))),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFEEF2FF)), borderRadius: BorderRadius.circular(20)),
              child: Text('ADMINISTRATOR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF6366F1)))),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('Overview of real activity in the app', style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        const SizedBox(height: 24),

        // Filters
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE0E7FF)), width: 2),
            boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 16, offset: const Offset(0, 4))],
          ),
          child: Column(
            children: [
              _buildDropdown('📅 Select Timeframe', selectedTimeframe, {
                'today': 'Last 24 Hours',
                'last7days': 'Last 7 Days',
                'last30days': 'Last 30 Days',
                'all': 'All Time',
              }, onTimeframeChanged),
            ],
          ),
        ),
        const SizedBox(height: 24),

        if (overviewLoading) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 16),
        ],
        if (overviewError != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ThemedColors.bg(const Color(0xFFFEE2E2)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: ThemedColors.fg(const Color(0xFFDC2626))),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    overviewError!,
                    style: TextStyle(color: ThemedColors.fg(const Color(0xFFDC2626)), fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Failed API calls, from the app and the server.
        const SystemAlertsPanel(),
        const SizedBox(height: 24),

        // Status Cards
        isMobile
            ? Column(children: _buildStatusCards())
            // Four across when there is room, otherwise two per row.
            : LayoutBuilder(
                builder: (context, constraints) {
                  final perRow = constraints.maxWidth >= 880 ? 4 : 2;
                  final cardWidth = (constraints.maxWidth - 12 * (perRow - 1)) / perRow;
                  return Wrap(
                    spacing: 12,
                    children: _buildStatusCards()
                        .map((card) => SizedBox(width: cardWidth, child: card))
                        .toList(),
                  );
                },
              ),
        const SizedBox(height: 24),

        // Users by role
        _buildDemographicsCard(),
      ],
    );
  }

  Widget _buildDropdown(String label, String value, Map<String, String> options, ValueChanged<String> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF374151)))),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF9FAFB)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ThemedColors.fg(const Color(0xFF333333))),
              items: options.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) { if (v != null) onChanged(v); },
            ),
          ),
        ),
      ],
    );
  }

  int _n(String key) => (overview?[key] as num?)?.toInt() ?? 0;

  List<Widget> _buildStatusCards() {
    final ready = overview != null;
    final acc = overview?['avg_accuracy_percent'] as num?;
    final atRisk = _n('children_at_risk');
    final moderate = _n('children_moderate');

    return [
      _StatusCard(
        title: 'Active Children',
        value: ready ? '${_n('active_children')}' : '…',
        icon: Icons.child_care_outlined,
        iconColor: ThemedColors.bg(const Color(0xFF6366F1)),
        bgColor: ThemedColors.bg(const Color(0xFFEEF2FF)),
        isHealthy: true,
      ),
      _StatusCard(
        title: 'Lesson Sessions',
        value: ready ? '${_n('sessions')}' : '…',
        icon: Icons.play_circle_outline,
        iconColor: ThemedColors.bg(const Color(0xFF8B5CF6)),
        bgColor: ThemedColors.bg(const Color(0xFFF3E8FF)),
        isHealthy: true,
      ),
      _StatusCard(
        title: 'Avg. Accuracy',
        value: !ready ? '…' : (acc == null ? '—' : '${acc.toStringAsFixed(1)}%'),
        icon: Icons.track_changes_outlined,
        iconColor: ThemedColors.bg(const Color(0xFF10B981)),
        bgColor: ThemedColors.bg(const Color(0xFFD1FAE5)),
        isHealthy: true,
      ),
      _StatusCard(
        title: 'Children at Risk · $moderate moderate',
        value: ready ? '$atRisk' : '…',
        icon: Icons.warning_amber_outlined,
        iconColor: ThemedColors.bg(const Color(0xFFF59E0B)),
        bgColor: ThemedColors.bg(const Color(0xFFFEF3C7)),
        isHealthy: atRisk == 0,
      ),
    ];
  }



  Widget _buildDemographicsCard() {
    final roles = (overview?['users_by_role'] as Map?) ?? const {};
    int r(String k) => (roles[k] as num?)?.toInt() ?? 0;

    final items = <DemographicItem>[
      DemographicItem(name: 'Parents', value: r('parent'), color: ThemedColors.bg(const Color(0xFF8B5CF6)), percentage: 0),
      DemographicItem(name: 'Teachers', value: r('teacher'), color: ThemedColors.bg(const Color(0xFF10B981)), percentage: 0),
      DemographicItem(name: 'Admins', value: r('admin'), color: ThemedColors.bg(const Color(0xFFF59E0B)), percentage: 0),
    ];
    final totalUsers = items.fold<int>(0, (s, e) => s + e.value);
    final totalChildren = _n('total_children');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('👥 Users by Role', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 4),
          Text('All-time totals (not affected by the timeframe)', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: totalUsers == 0
                ? Center(child: Text('No users yet', style: TextStyle(color: ThemedColors.fg(const Color(0xFF6B7280)))))
                : Stack(
              alignment: Alignment.center,
              children: [
                _DonutChart(items: items.map((d) => _PieSlice(label: d.name, value: d.value.toDouble(), color: d.color)).toList()),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$totalUsers', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('Accounts', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ...items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: item.color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Text(item.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
                Text('${item.value}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
              ],
            ),
          )),
          const Divider(height: 24),
          Row(
            children: [
              Icon(Icons.child_care_outlined, size: 18, color: ThemedColors.fg(const Color(0xFF6366F1))),
              const SizedBox(width: 8),
              Expanded(child: Text('Children registered', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
              Text('$totalChildren', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
            ],
          ),
        ],
      ),
    );
  }


}

// ─── Status Card ─────────────────────────────────────────────────────────────

class _StatusCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final bool isHealthy;

  const _StatusCard({required this.title, required this.value, required this.icon, required this.iconColor, required this.bgColor, required this.isHealthy});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: iconColor),
              ),
              Icon(
                isHealthy ? Icons.check_circle_outline : Icons.error_outline,
                color: isHealthy ? ThemedColors.fg(const Color(0xFF10B981)) : ThemedColors.fg(const Color(0xFFEF4444)),
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 4),
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        ],
      ),
    );
  }
}



// ─── Custom Charts (no external chart library needed) ───────────────────────

class _PieSlice {
  final String label;
  final double value;
  final Color color;
  const _PieSlice({required this.label, required this.value, required this.color});
}

class _DonutChart extends StatelessWidget {
  final List<_PieSlice> items;
  const _DonutChart({required this.items});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DonutPainter(items),
      size: const Size(double.infinity, double.infinity),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<_PieSlice> items;
  _DonutPainter(this.items);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 * 0.9;
    final innerRadius = radius * 0.55;
    final total = items.fold(0.0, (s, e) => s + e.value);
    double startAngle = -pi / 2;

    for (final item in items) {
      final sweep = (item.value / total) * 2 * pi;
      final paint = Paint()
        ..color = item.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius - innerRadius
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: (radius + innerRadius) / 2),
        startAngle,
        sweep - 0.05,
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.items != items;
}

