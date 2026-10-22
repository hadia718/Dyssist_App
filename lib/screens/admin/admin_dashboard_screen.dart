import 'package:flutter/material.dart';
import 'dart:math';
import '../../theme/app_theme.dart';
import 'admin_users_tab.dart';
import 'admin_ai_tab.dart';
import '../../screens/shared/settings_screen.dart';
import 'admin_content_review_tab.dart';

import '../../theme/themed_colors.dart';
// ─── Data Models ────────────────────────────────────────────────────────────

enum LogType { payment, api, user, system }

enum LogSeverity { info, warning, error }

class SystemLog {
  final int id;
  final String time;
  final LogType type;
  final String message;
  final LogSeverity severity;
  final String? invoice;
  final String? amount;
  final String? errorCode;
  final String? userId;
  final String? service;

  const SystemLog({
    required this.id,
    required this.time,
    required this.type,
    required this.message,
    required this.severity,
    this.invoice,
    this.amount,
    this.errorCode,
    this.userId,
    this.service,
  });
}

class DemographicItem {
  final String name;
  final int value;
  final Color color;
  final int percentage;
  const DemographicItem({required this.name, required this.value, required this.color, required this.percentage});
}

class SubscriptionItem {
  final String name;
  final int value;
  final int percentage;
  final Color color;
  const SubscriptionItem({required this.name, required this.value, required this.percentage, required this.color});
}

class AiDataPoint {
  final String time;
  final double latency;
  final double accuracy;
  const AiDataPoint({required this.time, required this.latency, required this.accuracy});
}

class DashboardData {
  final double uptime;
  final int activeUsers;
  final int apiLatency;
  final bool apiDegraded;
  final List<DemographicItem> demographics;
  final List<SubscriptionItem> subscriptionHealth;
  final int totalRevenue;
  final List<AiDataPoint> aiPerformance;
  final List<SystemLog> systemLogs;

  const DashboardData({
    required this.uptime,
    required this.activeUsers,
    required this.apiLatency,
    required this.apiDegraded,
    required this.demographics,
    required this.subscriptionHealth,
    required this.totalRevenue,
    required this.aiPerformance,
    required this.systemLogs,
  });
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
  String _selectedRegion = 'all';
  String _selectedTimeframe = 'last7days';
  String? _hoveredDemographic;
  String? _hoveredRevenue;
  SystemLog? _selectedLog;
  int _currentLogPage = 1;
  static const int _logsPerPage = 5;

  static const List<SystemLog> _allLogs = [
    SystemLog(id: 1, time: '2 min ago', type: LogType.payment, message: 'Subscription payment processed', severity: LogSeverity.info, invoice: 'INV-2024-00832', amount: '\$249.00'),
    SystemLog(id: 2, time: '8 min ago', type: LogType.api, message: 'Model B latency spike detected', severity: LogSeverity.warning, errorCode: 'API-WARN-502', service: 'AI Model B'),
    SystemLog(id: 3, time: '15 min ago', type: LogType.user, message: 'New school administrator registered', severity: LogSeverity.info, userId: 'ADM-8472', service: 'Authentication'),
    SystemLog(id: 4, time: '23 min ago', type: LogType.system, message: 'Database backup completed', severity: LogSeverity.info, service: 'Database Cluster'),
    SystemLog(id: 5, time: '31 min ago', type: LogType.payment, message: 'Payment failed - insufficient funds', severity: LogSeverity.error, invoice: 'INV-2024-00829', amount: '\$99.00'),
    SystemLog(id: 6, time: '45 min ago', type: LogType.api, message: 'Text-to-speech API response time improved', severity: LogSeverity.info, service: 'TTS API'),
    SystemLog(id: 7, time: '1h ago', type: LogType.user, message: 'Bulk user import completed', severity: LogSeverity.info, userId: 'BATCH-2024-03', service: 'User Management'),
    SystemLog(id: 8, time: '1h 15min ago', type: LogType.system, message: 'Cache service restarted', severity: LogSeverity.warning, service: 'Redis Cache'),
  ];

  DashboardData _generateData() {
    final rng = Random();
    final timeMultiplier = {'today': 0.1, 'last7days': 1.0, 'last30days': 3.5, 'all': 10.0}[_selectedTimeframe]!;
    final regionMultiplier = {'all': 1.0, 'north-america': 0.4, 'europe': 0.3, 'asia': 0.2, 'latam': 0.1}[_selectedRegion]!;
    final base = timeMultiplier * regionMultiplier;
    final apiDegraded = _selectedRegion == 'asia' && _selectedTimeframe == 'today';

    return DashboardData(
      uptime: _selectedTimeframe == 'today' ? 99.7 : 99.9,
      activeUsers: (12453 * base).floor(),
      apiLatency: _selectedRegion == 'asia' ? 145 : _selectedRegion == 'europe' ? 95 : 78,
      apiDegraded: apiDegraded,
      demographics: [
        DemographicItem(name: 'Students', value: (41200 * base).floor(), color: ThemedColors.bg(const Color(0xFF6366F1)), percentage: 68),
        DemographicItem(name: 'Parents', value: (15300 * base).floor(), color: ThemedColors.bg(const Color(0xFF8B5CF6)), percentage: 25),
        DemographicItem(name: 'Teachers', value: (3200 * base).floor(), color: ThemedColors.bg(const Color(0xFF10B981)), percentage: 5),
        DemographicItem(name: 'Admins', value: (850 * base).floor(), color: ThemedColors.bg(const Color(0xFFF59E0B)), percentage: 2),
      ],
      subscriptionHealth: [
        SubscriptionItem(name: 'B2B (Schools)', value: (2400000 * base).floor(), percentage: 65, color: ThemedColors.bg(const Color(0xFF6366F1))),
        SubscriptionItem(name: 'B2C (Parents)', value: (1290000 * base).floor(), percentage: 35, color: ThemedColors.bg(const Color(0xFF8B5CF6))),
      ],
      totalRevenue: (3690000 * base).floor(),
      aiPerformance: [
        AiDataPoint(time: '12h ago', latency: 42 + rng.nextDouble() * 15, accuracy: 94 + rng.nextDouble() * 4),
        AiDataPoint(time: '10h ago', latency: 38 + rng.nextDouble() * 15, accuracy: 95 + rng.nextDouble() * 3),
        AiDataPoint(time: '8h ago', latency: 45 + rng.nextDouble() * 15, accuracy: 93 + rng.nextDouble() * 5),
        AiDataPoint(time: '6h ago', latency: 40 + rng.nextDouble() * 15, accuracy: 96 + rng.nextDouble() * 2),
        AiDataPoint(time: '4h ago', latency: 43 + rng.nextDouble() * 15, accuracy: 95 + rng.nextDouble() * 3),
        AiDataPoint(time: '2h ago', latency: 47 + rng.nextDouble() * 15, accuracy: 94 + rng.nextDouble() * 4),
        AiDataPoint(time: 'Now', latency: 45 + rng.nextDouble() * 10, accuracy: 96 + rng.nextDouble() * 2),
      ],
      systemLogs: _allLogs,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _generateData();
    final totalPages = (data.systemLogs.length / _logsPerPage).ceil();
    final paginatedLogs = data.systemLogs.skip((_currentLogPage - 1) * _logsPerPage).take(_logsPerPage).toList();
    final isMobile = MediaQuery.of(context).size.width < 600;

    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF1F3F9)),
      body: Stack(
        children: [
          if (isMobile)
            _buildMobileLayout(context, data, paginatedLogs, totalPages)
          else
            _buildDesktopLayout(context, data, paginatedLogs, totalPages),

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
                  onLogout: widget.onLogout,
                ),
              ),
            ),

          // Log detail bottom sheet overlay
          if (_selectedLog != null) ...[
            GestureDetector(
              onTap: () => setState(() => _selectedLog = null),
              child: Container(color: ThemedColors.bg(Colors.black54)),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: _LogDetailSheet(
                log: _selectedLog!,
                onClose: () => setState(() => _selectedLog = null),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context, DashboardData data, List<SystemLog> paginatedLogs, int totalPages) {
    return Column(
      children: [
        _MobileHeader(
          isMobileMenuOpen: _isMobileMenuOpen,
          onMenuTap: () => setState(() => _isMobileMenuOpen = !_isMobileMenuOpen),
        ),
        Expanded(
          child: _buildContent(data, paginatedLogs, totalPages, isMobile: true),
        ),
      ],
    );
  }

  Widget _buildDesktopLayout(BuildContext context, DashboardData data, List<SystemLog> paginatedLogs, int totalPages) {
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
              onLogout: widget.onLogout,
            ),
          ),
        ),
        Expanded(
          child: _buildContent(data, paginatedLogs, totalPages, isMobile: false),
        ),
      ],
    );
  }

  Widget _buildContent(DashboardData data, List<SystemLog> paginatedLogs, int totalPages, {required bool isMobile}) {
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
        data: data,
        selectedRegion: _selectedRegion,
        onRegionChanged: (v) => setState(() { _selectedRegion = v; _currentLogPage = 1; }),
        selectedTimeframe: _selectedTimeframe,
        onTimeframeChanged: (v) => setState(() { _selectedTimeframe = v; _currentLogPage = 1; }),
        hoveredDemographic: _hoveredDemographic,
        onDemographicHover: (v) => setState(() => _hoveredDemographic = v),
        hoveredRevenue: _hoveredRevenue,
        onRevenueHover: (v) => setState(() => _hoveredRevenue = v),
        paginatedLogs: paginatedLogs,
        currentLogPage: _currentLogPage,
        totalPages: totalPages,
        onPageChanged: (p) => setState(() => _currentLogPage = p),
        onLogTap: (log) => setState(() => _selectedLog = log),
        isMobile: isMobile,
      ),
    );
  }
}

// ─── Mobile Header ───────────────────────────────────────────────────────────

class _MobileHeader extends StatelessWidget {
  final bool isMobileMenuOpen;
  final VoidCallback onMenuTap;

  const _MobileHeader({required this.isMobileMenuOpen, required this.onMenuTap});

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
              child: Text('ST', style: TextStyle(color: ThemedColors.fg(Colors.white), fontWeight: FontWeight.w600, fontSize: 13)),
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
    {'id': 'system-health', 'label': 'System Health', 'icon': Icons.monitor_heart_outlined},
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
          child: Padding(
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
                        Text(
                          item['label'] as String,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                            color: isActive ? ThemedColors.fg(const Color(0xFF6366F1)) : ThemedColors.fg(const Color(0xFF333333)),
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
  final DashboardData data;
  final String selectedRegion;
  final ValueChanged<String> onRegionChanged;
  final String selectedTimeframe;
  final ValueChanged<String> onTimeframeChanged;
  final String? hoveredDemographic;
  final ValueChanged<String?> onDemographicHover;
  final String? hoveredRevenue;
  final ValueChanged<String?> onRevenueHover;
  final List<SystemLog> paginatedLogs;
  final int currentLogPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<SystemLog> onLogTap;
  final bool isMobile;

  const _DashboardContent({
    required this.data,
    required this.selectedRegion,
    required this.onRegionChanged,
    required this.selectedTimeframe,
    required this.onTimeframeChanged,
    required this.hoveredDemographic,
    required this.onDemographicHover,
    required this.hoveredRevenue,
    required this.onRevenueHover,
    required this.paginatedLogs,
    required this.currentLogPage,
    required this.totalPages,
    required this.onPageChanged,
    required this.onLogTap,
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
                'Welcome, Ms. Sarah Thompson',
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
        Text('Real-time platform monitoring and analytics', style: TextStyle(fontSize: 15, color: ThemedColors.fg(const Color(0xFF6B7280)))),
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
              _buildDropdown('📍 Select School/Region', selectedRegion, {
                'all': '🌎 All Regions',
                'north-america': '🇺🇸 North America',
                'europe': '🇪🇺 Europe',
                'asia': '🌏 Asia',
                'latam': '🌎 Latin America',
              }, onRegionChanged),
              const SizedBox(height: 12),
              _buildDropdown('📅 Select Timeframe', selectedTimeframe, {
                'today': 'Today',
                'last7days': 'Last 7 Days',
                'last30days': 'Last 30 Days',
                'all': 'All Time',
              }, onTimeframeChanged),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Status Cards
        isMobile
            ? Column(children: _buildStatusCards())
            : Row(
          children: _buildStatusCards()
              .map((card) => Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: card)))
              .toList(),
        ),
        const SizedBox(height: 24),

        // Uptime Bar
        _buildUptimeBar(),
        const SizedBox(height: 24),

        // Demographics + Subscription
        if (isMobile) ...[
          _buildDemographicsCard(),
          const SizedBox(height: 16),
          _buildSubscriptionCard(),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildDemographicsCard()),
              const SizedBox(width: 16),
              Expanded(child: _buildSubscriptionCard()),
            ],
          ),
        const SizedBox(height: 24),

        // AI Performance Chart
        _buildAiPerformanceCard(),
        const SizedBox(height: 24),

        // System Logs
        _buildSystemLogsCard(),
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

  List<Widget> _buildStatusCards() {
    return [
      _StatusCard(title: 'System Uptime', value: '${data.uptime}%', icon: Icons.dns_outlined, iconColor: ThemedColors.bg(const Color(0xFF10B981)), bgColor: ThemedColors.bg(const Color(0xFFD1FAE5)), isHealthy: data.uptime >= 99.5),
      _StatusCard(title: 'Active Users', value: _formatNumber(data.activeUsers), icon: Icons.people_outline, iconColor: ThemedColors.bg(const Color(0xFF6366F1)), bgColor: ThemedColors.bg(const Color(0xFFEEF2FF)), isHealthy: true),
      _StatusCard(title: 'API Latency', value: data.apiDegraded ? 'OFFLINE' : '${data.apiLatency}ms', icon: Icons.bolt_outlined, iconColor: data.apiDegraded ? ThemedColors.bg(const Color(0xFFEF4444)) : ThemedColors.bg(const Color(0xFFF59E0B)), bgColor: data.apiDegraded ? ThemedColors.bg(const Color(0xFFFEE2E2)) : ThemedColors.bg(const Color(0xFFFEF3C7)), isHealthy: !data.apiDegraded),
      _StatusCard(title: 'Database Health', value: '99.9%', icon: Icons.storage_outlined, iconColor: ThemedColors.bg(const Color(0xFF8B5CF6)), bgColor: ThemedColors.bg(const Color(0xFFF3E8FF)), isHealthy: true),
    ];
  }

  Widget _buildUptimeBar() {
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
          Text('📊 Live System Uptime', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Container(height: 32, color: ThemedColors.bg(const Color(0xFFF3F4F6))),
                FractionallySizedBox(
                  widthFactor: data.uptime / 100,
                  child: Container(
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [ThemedColors.bg(const Color(0xFF10B981)), ThemedColors.bg(const Color(0xFF34D399))]),
                    ),
                  ),
                ),
                SizedBox(
                  height: 32,
                  child: Center(
                    child: Text('${data.uptime}% Uptime', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDemographicsCard() {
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
          Text('👥 User Demographics', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: _DonutChart(items: data.demographics.map((d) => _PieSlice(label: d.name, value: d.value.toDouble(), color: d.color)).toList()),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: data.demographics.map((item) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: item.color, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(item.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
              ],
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard() {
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
          Text('💰 Subscription Health', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                _DonutChart(items: data.subscriptionHealth.map((s) => _PieSlice(label: s.name, value: s.value.toDouble(), color: s.color)).toList()),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('\$${(data.totalRevenue / 1000).toStringAsFixed(0)}K', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                    Text('Total Revenue', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ...data.subscriptionHealth.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: item.color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Text(item.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333))))),
                Text('\$${(item.value / 1000).toStringAsFixed(0)}K', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF10B981)))),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildAiPerformanceCard() {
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
          Text('🤖 AI Model Performance (Live Monitoring)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: _LineChart(dataPoints: data.aiPerformance),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(ThemedColors.bg(const Color(0xFFF59E0B)), 'Latency (ms)'),
              const SizedBox(width: 24),
              _legendDot(ThemedColors.bg(const Color(0xFF10B981)), 'Accuracy (%)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
    ],
  );

  Widget _buildSystemLogsCard() {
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
          Text('📋 Recent System Events', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 16),
          ...paginatedLogs.map((log) => _LogItem(log: log, onTap: () => onLogTap(log))),
          const SizedBox(height: 16),
          // Pagination
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pageBtn(Icons.chevron_left, currentLogPage > 1 ? () => onPageChanged(currentLogPage - 1) : null),
              ...List.generate(totalPages, (i) => i + 1).map((page) => GestureDetector(
                onTap: () => onPageChanged(page),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: currentLogPage == page ? ThemedColors.bg(const Color(0xFF6366F1)) : ThemedColors.bg(Colors.white),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                  ),
                  child: Center(
                    child: Text('$page', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: currentLogPage == page ? ThemedColors.fg(Colors.white) : ThemedColors.fg(const Color(0xFF333333)))),
                  ),
                ),
              )),
              _pageBtn(Icons.chevron_right, currentLogPage < totalPages ? () => onPageChanged(currentLogPage + 1) : null),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageBtn(IconData icon, VoidCallback? onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 36,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: onTap == null ? ThemedColors.bg(const Color(0xFFF3F4F6)) : ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
      ),
      child: Icon(icon, size: 20, color: ThemedColors.fg(const Color(0xFF6B7280))),
    ),
  );

  String _formatNumber(int n) {
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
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

// ─── Log Item ────────────────────────────────────────────────────────────────

class _LogItem extends StatelessWidget {
  final SystemLog log;
  final VoidCallback onTap;

  const _LogItem({required this.log, required this.onTap});

  @override
  Widget build(BuildContext context) {
    Color iconBg;
    IconData iconData;
    Color iconColor;

    switch (log.severity) {
      case LogSeverity.error:
        iconBg = ThemedColors.bg(const Color(0xFFFEE2E2));
        break;
      case LogSeverity.warning:
        iconBg = ThemedColors.bg(const Color(0xFFFEF3C7));
        break;
      default:
        iconBg = ThemedColors.bg(const Color(0xFFDBEAFE));
    }

    switch (log.type) {
      case LogType.payment:
        iconData = Icons.credit_card_outlined;
        iconColor = ThemedColors.bg(const Color(0xFF6366F1));
        break;
      case LogType.api:
        iconData = Icons.psychology_outlined;
        iconColor = ThemedColors.bg(const Color(0xFF8B5CF6));
        break;
      case LogType.user:
        iconData = Icons.people_outline;
        iconColor = ThemedColors.bg(const Color(0xFF10B981));
        break;
      case LogType.system:
        iconData = Icons.dns_outlined;
        iconColor = ThemedColors.bg(const Color(0xFFF59E0B));
        break;
    }

    Color severityBg;
    Color severityText;
    switch (log.severity) {
      case LogSeverity.error:
        severityBg = ThemedColors.bg(const Color(0xFFFEE2E2));
        severityText = ThemedColors.bg(const Color(0xFFDC2626));
        break;
      case LogSeverity.warning:
        severityBg = ThemedColors.bg(const Color(0xFFFEF3C7));
        severityText = ThemedColors.bg(const Color(0xFFD97706));
        break;
      default:
        severityBg = ThemedColors.bg(const Color(0xFFE5E7EB));
        severityText = ThemedColors.fg(const Color(0xFF6B7280));
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThemedColors.bg(const Color(0xFFF9FAFB)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(8)),
              child: Icon(iconData, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: severityBg, borderRadius: BorderRadius.circular(4)),
                        child: Text(log.severity.name.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: severityText)),
                      ),
                      Text(log.time, style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(log.message, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF333333)))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Log Detail Sheet ─────────────────────────────────────────────────────────

class _LogDetailSheet extends StatelessWidget {
  final SystemLog log;
  final VoidCallback onClose;

  const _LogDetailSheet({required this.log, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x33000000)), blurRadius: 40, offset: const Offset(0, -4))],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 40, height: 5, decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFE5E7EB)), borderRadius: BorderRadius.circular(3))),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Event Details', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ThemedColors.fg(const Color(0xFF333333)))),
                  Text(log.time, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ]),
                GestureDetector(
                  onTap: onClose,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF3F4F6)), borderRadius: BorderRadius.circular(8)),
                    child: Icon(Icons.close, size: 22, color: ThemedColors.fg(const Color(0xFF6B7280))),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _detailBox('EVENT TYPE', log.type.name.toUpperCase()),
            const SizedBox(height: 12),
            _detailBox('MESSAGE', log.message),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              width: double.infinity,
              decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF9FAFB)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ADDITIONAL DETAILS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 10),
                  if (log.invoice != null) _detailRow('Invoice ID:', log.invoice!, ThemedColors.fg(const Color(0xFF333333))),
                  if (log.amount != null) _detailRow('Amount:', log.amount!, ThemedColors.bg(const Color(0xFF10B981))),
                  if (log.errorCode != null) _detailRow('Error Code:', log.errorCode!, ThemedColors.bg(const Color(0xFFEF4444))),
                  if (log.userId != null) _detailRow('User ID:', log.userId!, ThemedColors.fg(const Color(0xFF333333))),
                  if (log.service != null) _detailRow('Service:', log.service!, ThemedColors.fg(const Color(0xFF333333))),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onClose,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemedColors.bg(const Color(0xFF6366F1)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: Text('Close', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ThemedColors.fg(Colors.white))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailBox(String label, String value) => Container(
    padding: const EdgeInsets.all(16),
    width: double.infinity,
    decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFF9FAFB)), borderRadius: BorderRadius.circular(12), border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ThemedColors.fg(const Color(0xFF6B7280)))),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
    ]),
  );

  Widget _detailRow(String label, String value, Color valueColor) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: valueColor)),
      ],
    ),
  );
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

class _LineChart extends StatelessWidget {
  final List<AiDataPoint> dataPoints;
  const _LineChart({required this.dataPoints});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LineChartPainter(dataPoints),
      size: const Size(double.infinity, double.infinity),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<AiDataPoint> points;
  _LineChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final latencyPaint = Paint()..color = ThemedColors.bg(const Color(0xFFF59E0B))..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    final accuracyPaint = Paint()..color = ThemedColors.bg(const Color(0xFF10B981))..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    final gridPaint = Paint()..color = ThemedColors.bg(const Color(0xFFE5E7EB))..strokeWidth = 1;

    final n = points.length;
    final dx = size.width / (n - 1);

    // Grid lines
    for (int i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Latency line (0–100ms range, normalised)
    final latPath = Path();
    for (int i = 0; i < n; i++) {
      final x = i * dx;
      final y = size.height - (points[i].latency / 100).clamp(0.0, 1.0) * size.height;
      i == 0 ? latPath.moveTo(x, y) : latPath.lineTo(x, y);
    }
    canvas.drawPath(latPath, latencyPaint);

    // Accuracy line (80–100% range)
    final accPath = Path();
    for (int i = 0; i < n; i++) {
      final x = i * dx;
      final y = size.height - ((points[i].accuracy - 80) / 20).clamp(0.0, 1.0) * size.height;
      i == 0 ? accPath.moveTo(x, y) : accPath.lineTo(x, y);
    }
    canvas.drawPath(accPath, accuracyPaint);

    // Dots
    final dotPaintL = Paint()..color = ThemedColors.bg(const Color(0xFFF59E0B))..style = PaintingStyle.fill;
    final dotPaintA = Paint()..color = ThemedColors.bg(const Color(0xFF10B981))..style = PaintingStyle.fill;
    for (int i = 0; i < n; i++) {
      final x = i * dx;
      canvas.drawCircle(Offset(x, size.height - (points[i].latency / 100).clamp(0.0, 1.0) * size.height), 4, dotPaintL);
      canvas.drawCircle(Offset(x, size.height - ((points[i].accuracy - 80) / 20).clamp(0.0, 1.0) * size.height), 4, dotPaintA);
    }

    // X-axis labels
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i < n; i++) {
      tp.text = TextSpan(
        text: points[i].time,
        style: TextStyle(fontSize: 9, color: ThemedColors.fg(const Color(0xFF6B7280))),
      );
      tp.layout();
      tp.paint(canvas, Offset(i * dx - tp.width / 2, size.height + 4));
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter old) => old.points != points;
}