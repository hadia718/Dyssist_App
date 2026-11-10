import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/companion_controller.dart';

import '../../theme/themed_colors.dart';
// ── Station Model ──────────────────────────────────────────
enum StationStatus { completed, current, locked }

class _Station {
  final int id;
  final String name;
  final String subtitle;
  final String emoji;
  final StationStatus status;
  final int progress;

  const _Station({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.emoji,
    required this.status,
    required this.progress,
  });
}

// ── Screen ─────────────────────────────────────────────────
class FullLearningMapScreen extends StatefulWidget {
  final VoidCallback onBack;

  const FullLearningMapScreen({super.key, required this.onBack});

  @override
  State<FullLearningMapScreen> createState() =>
      _FullLearningMapScreenState();
}

class _FullLearningMapScreenState extends State<FullLearningMapScreen> {
  _Station? _selectedStation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reportMapContext();
    });
  }

  void _reportMapContext() {
    if (!mounted) return;
    final station = _selectedStation;
    context.read<CompanionController>().updateScreenContext({
      'screen': 'full_learning_map',
      'selected_station': station?.name,
      'description': station == null
          ? 'Child is viewing the full learning map/journey of stations.'
          : 'Child opened the "${station.name}" station on the map '
          '(${station.subtitle}), status: ${station.status.name}, '
          'progress: ${station.progress}%.',
    });
  }

  static const _stations = [
    _Station(id: 1, name: 'Letter Match',  subtitle: 'Learn Your ABCs',        emoji: '🎯', status: StationStatus.completed, progress: 100),
    _Station(id: 2, name: 'Color Splash',  subtitle: 'Visual Recognition',      emoji: '🎨', status: StationStatus.completed, progress: 95),
    _Station(id: 3, name: 'Camp',          subtitle: 'Reading Skills',           emoji: '⛺', status: StationStatus.current,   progress: 45),
    _Station(id: 4, name: 'Sound Hunt',    subtitle: 'Phonics Practice',         emoji: '🎵', status: StationStatus.locked,    progress: 0),
    _Station(id: 5, name: 'Peak',          subtitle: 'Spelling Challenge',       emoji: '⛰️', status: StationStatus.locked,    progress: 0),
    _Station(id: 6, name: 'Word Forest',   subtitle: 'Vocabulary Builder',       emoji: '🌲', status: StationStatus.locked,    progress: 0),
    _Station(id: 7, name: 'Story Island',  subtitle: 'Reading Comprehension',    emoji: '🏝️', status: StationStatus.locked,    progress: 0),
    _Station(id: 8, name: 'Castle',        subtitle: 'Master Level',             emoji: '🏰', status: StationStatus.locked,    progress: 0),
  ];

  Color _stationColor(StationStatus s) {
    switch (s) {
      case StationStatus.completed: return ThemedColors.bg(const Color(0xFF6FCF97));
      case StationStatus.current:   return ThemedColors.bg(const Color(0xFFF59E0B));
      case StationStatus.locked:    return ThemedColors.fg(const Color(0xFF9CA3AF));
    }
  }

  Color _statusBg(StationStatus s) {
    switch (s) {
      case StationStatus.completed: return ThemedColors.bg(const Color(0xFFD1FAE5));
      case StationStatus.current:   return ThemedColors.bg(const Color(0xFFFEF3C7));
      case StationStatus.locked:    return ThemedColors.bg(const Color(0xFFF3F4F6));
    }
  }

  Color _statusFg(StationStatus s) {
    switch (s) {
      case StationStatus.completed: return ThemedColors.bg(const Color(0xFF059669));
      case StationStatus.current:   return ThemedColors.bg(const Color(0xFFD97706));
      case StationStatus.locked:    return ThemedColors.fg(const Color(0xFF6B7280));
    }
  }

  String _statusMessage(StationStatus s) {
    switch (s) {
      case StationStatus.completed: return '🎉 Congratulations! You completed this station!';
      case StationStatus.current:   return '🚀 Keep going! You\'re doing great!';
      case StationStatus.locked:    return '🔒 Complete previous stations to unlock this one.';
    }
  }

  // ── BUILD ─────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedStation == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        setState(() => _selectedStation = null);
        _reportMapContext();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemedColors.bg(const Color(0xFFF8F9FC)),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _buildHeader(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                    child: Column(
                      children: [
                        _buildProgressSummary(),
                        const SizedBox(height: 24),
                        _buildStationList(),
                        const SizedBox(height: 20),
                        _buildLegend(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_selectedStation != null) _buildBackdrop(),
            if (_selectedStation != null) _buildBottomSheet(),
          ],
        ),
      ),
    );
  }

  // ── HEADER ────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        border: Border(bottom: BorderSide(color: ThemedColors.line(const Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: ThemedColors.fg(const Color(0xFF6366F1)), size: 24),
            onPressed: widget.onBack,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '🗺️ Your Learning Journey',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(const Color(0xFF333333)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── PROGRESS SUMMARY ──────────────────────────────────────
  Widget _buildProgressSummary() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [ThemedColors.bg(const Color(0xFF6366F1)), ThemedColors.bg(const Color(0xFF8B5CF6))],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(const Color(0xFF6366F1)).withOpacity(0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your Progress',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: ThemedColors.fg(Colors.white))),
          const SizedBox(height: 16),
          Row(
            children: [
              _statBox('Completed', '2/8'),
              const SizedBox(width: 16),
              _statBox('In Progress', '1'),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Overall',
                        style: TextStyle(
                            fontSize: 14,
                            color: ThemedColors.fg(Colors.white70))),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: 0.35,
                        minHeight: 12,
                        backgroundColor: ThemedColors.bg(Colors.white30),
                        valueColor: AlwaysStoppedAnimation(ThemedColors.bg(Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('35% Complete',
                        style: TextStyle(
                            fontSize: 12, color: ThemedColors.fg(Colors.white70))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 14, color: ThemedColors.fg(Colors.white70))),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: ThemedColors.fg(Colors.white))),
      ],
    );
  }

  // ── STATION LIST ──────────────────────────────────────────
  Widget _buildStationList() {
    return Column(
      children: _stations.asMap().entries.map((entry) {
        final i = entry.key;
        final station = entry.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildStationCard(station, i),
        );
      }).toList(),
    );
  }

  Widget _buildStationCard(_Station station, int index) {
    final color = _stationColor(station.status);
    final isLocked = station.status == StationStatus.locked;
    final isCurrent = station.status == StationStatus.current;

    return GestureDetector(
      onTap: () {
        setState(() => _selectedStation = station);
        _reportMapContext();
      },
      child: Opacity(
        opacity: isLocked ? 0.65 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isCurrent
                  ? ThemedColors.line(const Color(0xFFF59E0B))
                  : ThemedColors.line(const Color(0xFFE5E7EB)),
              width: isCurrent ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: ThemedColors.bg(Colors.black).withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Station circle
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: ThemedColors.line(Colors.white), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: color.withOpacity(0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(station.emoji,
                          style: const TextStyle(fontSize: 32)),
                    ),
                  ),
                  // Status badge
                  Positioned(
                    top: -4,
                    right: -4,
                    child: _statusBadge(station.status),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            station.name,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(const Color(0xFF333333)),
                            ),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: ThemedColors.bg(const Color(0xFFFEF3C7)),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('Current',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: ThemedColors.fg(const Color(0xFFD97706)))),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(station.subtitle,
                        style: TextStyle(
                            fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    if (station.status != StationStatus.locked) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: station.progress / 100,
                          minHeight: 6,
                          backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                          valueColor: AlwaysStoppedAnimation(color),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('${station.progress}%',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: color)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isLocked ? Icons.chevron_right : Icons.chevron_right,
                color: ThemedColors.fg(const Color(0xFF9CA3AF)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(StationStatus status) {
    switch (status) {
      case StationStatus.completed:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.check_circle,
              size: 22, color: ThemedColors.fg(const Color(0xFF6FCF97))),
        );
      case StationStatus.locked:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: ThemedColors.bg(Colors.white),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.lock,
              size: 14, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
        );
      case StationStatus.current:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFEF4444)),
            shape: BoxShape.circle,
          ),
        );
    }
  }

  // ── LEGEND ────────────────────────────────────────────────
  Widget _buildLegend() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ThemedColors.bg(Colors.black).withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Legend',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _legendDot(ThemedColors.bg(const Color(0xFF6FCF97)), 'Completed'),
              _legendDot(ThemedColors.bg(const Color(0xFFF59E0B)), 'In Progress'),
              _legendDot(ThemedColors.fg(const Color(0xFF9CA3AF)), 'Locked'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '💡 Tap any station to see details and progress',
            style: TextStyle(
                fontSize: 13,
                color: ThemedColors.fg(const Color(0xFF6B7280)),
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
      ],
    );
  }

  // ── BACKDROP ──────────────────────────────────────────────
  Widget _buildBackdrop() {
    return GestureDetector(
      onTap: () {
        setState(() => _selectedStation = null);
        _reportMapContext();
      },
      child: Container(color: ThemedColors.bg(Colors.black54)),
    );
  }

  // ── BOTTOM SHEET ──────────────────────────────────────────
  Widget _buildBottomSheet() {
    final station = _selectedStation!;
    final color = _stationColor(station.status);
    final isLocked = station.status == StationStatus.locked;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: ThemedColors.bg(const Color(0x1F000000)),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            const SizedBox(height: 12),
            Container(
              width: 48,
              height: 6,
              decoration: BoxDecoration(
                color: ThemedColors.bg(const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 8),
            // Close button
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                icon: Icon(Icons.close, color: ThemedColors.fg(const Color(0xFF6B7280))),
                onPressed: () {
                  setState(() => _selectedStation = null);
                  _reportMapContext();
                },
              ),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: Column(
                children: [
                  // Emoji circle
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: color.withOpacity(0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(station.emoji,
                          style: const TextStyle(fontSize: 46)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(station.name,
                      style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                  const SizedBox(height: 6),
                  Text(station.subtitle,
                      style: TextStyle(
                          fontSize: 16, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 20),
                  // Progress bar
                  if (!isLocked) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Progress',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ThemedColors.fg(const Color(0xFF333333)))),
                        Text('${station.progress}%',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: color)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: station.progress / 100,
                        minHeight: 12,
                        backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  // Status message
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _statusBg(station.status),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _statusMessage(station.status),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 14,
                          color: _statusFg(station.status),
                          height: 1.6),
                    ),
                  ),
                  // Action button
                  if (!isLocked) ...[
                    const SizedBox(height: 20),
                    GestureDetector(
                      onTap: () {
                        setState(() => _selectedStation = null);
                        _reportMapContext();
                      },
                      child: Container(
                        width: double.infinity,
                        padding:
                        const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              ThemedColors.bg(const Color(0xFF6366F1)),
                              ThemedColors.bg(const Color(0xFF8B5CF6))
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: ThemedColors.bg(const Color(0xFF6366F1))
                                  .withOpacity(0.4),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Text(
                          station.status == StationStatus.completed
                              ? 'Replay Station'
                              : 'Continue Learning',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: ThemedColors.fg(Colors.white)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}