// lib/screens/child/full_learning_map_screen.dart

import 'package:flutter/material.dart';

// ─── Data Model ───────────────────────────────────────────────────────────────
// Reuse StationStatus from map_tab.dart — import it here

enum _StationStatus { completed, current, locked }

class _Station {
  final int id;
  final String name;
  final String subtitle;
  final String emoji;
  final _StationStatus status;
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

// ─── FullLearningMapScreen ────────────────────────────────────────────────────

class FullLearningMapScreen extends StatefulWidget {
  final VoidCallback onBack;

  const FullLearningMapScreen({super.key, required this.onBack});

  @override
  State<FullLearningMapScreen> createState() => _FullLearningMapScreenState();
}

class _FullLearningMapScreenState extends State<FullLearningMapScreen> {
  _Station? _selectedStation;

  static const List<_Station> _stations = [
    _Station(id: 1, name: 'Letter Match',  subtitle: 'Learn Your ABCs',          emoji: '🎯', status: _StationStatus.completed, progress: 100),
    _Station(id: 2, name: 'Color Splash',  subtitle: 'Visual Recognition',        emoji: '🎨', status: _StationStatus.completed, progress: 95),
    _Station(id: 3, name: 'Camp',          subtitle: 'Reading Skills',             emoji: '⛺', status: _StationStatus.current,   progress: 45),
    _Station(id: 4, name: 'Sound Hunt',    subtitle: 'Phonics Practice',           emoji: '🎵', status: _StationStatus.locked,    progress: 0),
    _Station(id: 5, name: 'Peak',          subtitle: 'Spelling Challenge',         emoji: '⛰️', status: _StationStatus.locked,    progress: 0),
    _Station(id: 6, name: 'Word Forest',   subtitle: 'Vocabulary Builder',         emoji: '🌲', status: _StationStatus.locked,    progress: 0),
    _Station(id: 7, name: 'Story Island',  subtitle: 'Reading Comprehension',      emoji: '🏝️', status: _StationStatus.locked,    progress: 0),
    _Station(id: 8, name: 'Castle',        subtitle: 'Master Level',               emoji: '🏰', status: _StationStatus.locked,    progress: 0),
  ];

  Color _stationColor(_StationStatus s) {
    switch (s) {
      case _StationStatus.completed: return const Color(0xFF6FCF97);
      case _StationStatus.current:   return const Color(0xFFF59E0B);
      case _StationStatus.locked:    return const Color(0xFF9CA3AF);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      body: Stack(
        children: [
          Column(
            children: [
              // Sticky header
              _Header(onBack: widget.onBack),

              // Scrollable content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 100),
                  child: Column(
                    children: [
                      // Progress summary
                      _ProgressCard(),
                      const SizedBox(height: 32),

                      // Map canvas
                      _MapCanvas(
                        stations: _stations,
                        stationColor: _stationColor,
                        onTap: (s) => setState(() => _selectedStation = s),
                      ),
                      const SizedBox(height: 32),

                      // Legend
                      _LegendCard(),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Bottom-sheet modal
          if (_selectedStation != null)
            _StationBottomSheet(
              station: _selectedStation!,
              stationColor: _stationColor(_selectedStation!.status),
              onClose: () => setState(() => _selectedStation = null),
              onAction: () => setState(() => _selectedStation = null),
            ),
        ],
      ),
    );
  }
}

// ─── _Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final VoidCallback onBack;
  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 72,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: onBack,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    size: 22, color: Color(0xFF6366F1)),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              '🗺️ Your Learning Journey',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: Color(0xFF333333),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _ProgressCard ────────────────────────────────────────────────────────────

class _ProgressCard extends StatefulWidget {
  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D6366F1),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your Progress',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  )),
              const SizedBox(height: 12),
              Row(
                children: [
                  // Completed
                  _ProgressStat(label: 'Completed', value: '2/8'),
                  const SizedBox(width: 24),
                  // In Progress
                  _ProgressStat(label: 'In Progress', value: '1'),
                  const SizedBox(width: 24),

                  // Overall bar
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Overall',
                            style: TextStyle(
                                fontSize: 14,
                                color: Colors.white,
                                height: 1.4)),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: 0.35,
                            minHeight: 12,
                            backgroundColor:
                            Colors.white.withValues(alpha: 0.3),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                Colors.white),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text('35% Complete',
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.white)),
                      ],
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

class _ProgressStat extends StatelessWidget {
  final String label;
  final String value;
  const _ProgressStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 14, color: Colors.white, height: 1.4)),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            )),
      ],
    );
  }
}

// ─── _MapCanvas ───────────────────────────────────────────────────────────────

class _MapCanvas extends StatelessWidget {
  final List<_Station> stations;
  final Color Function(_StationStatus) stationColor;
  final void Function(_Station) onTap;

  const _MapCanvas({
    required this.stations,
    required this.stationColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const double nodeSize = 80;
    const double rowHeight = 110;
    final double totalHeight = stations.length * rowHeight + 60;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        children: [
          // Dashed winding path
          Positioned.fill(
            child: CustomPaint(
              painter: _WindingPathPainter(
                  count: stations.length, rowHeight: rowHeight),
            ),
          ),

          // Station nodes
          ...stations.asMap().entries.map((e) {
            final index = e.key;
            final station = e.value;
            final isLeft = index % 2 == 0;
            final screenW = MediaQuery.of(context).size.width - 32;
            final top = 20.0 + index * rowHeight;
            final left = isLeft
                ? screenW * 0.20 - nodeSize / 2
                : screenW * 0.62 - nodeSize / 2;

            return Positioned(
              top: top,
              left: left,
              child: _StationNode(
                station: station,
                size: nodeSize,
                color: stationColor(station.status),
                animationDelay: 200 + index * 80,
                onTap: () => onTap(station),
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ─── _WindingPathPainter ──────────────────────────────────────────────────────

class _WindingPathPainter extends CustomPainter {
  final int count;
  final double rowHeight;

  const _WindingPathPainter({required this.count, required this.rowHeight});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC5D9E8)
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final cx = size.width / 2;
    path.moveTo(cx, 30);

    for (int i = 0; i < count - 1; i++) {
      final y1 = 20.0 + i * rowHeight + 40;
      final y2 = y1 + rowHeight;
      final cp = i % 2 == 0 ? cx - 55 : cx + 55;
      path.quadraticBezierTo(cp, (y1 + y2) / 2, cx, y2);
    }

    _drawDashed(canvas, path, paint, dash: 16, gap: 12);
  }

  void _drawDashed(Canvas canvas, Path path, Paint paint,
      {required double dash, required double gap}) {
    for (final metric in path.computeMetrics()) {
      double d = 0;
      bool draw = true;
      while (d < metric.length) {
        final len = draw ? dash : gap;
        if (draw) {
          canvas.drawPath(metric.extractPath(d, d + len), paint);
        }
        d += len;
        draw = !draw;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─── _StationNode ─────────────────────────────────────────────────────────────

class _StationNode extends StatefulWidget {
  final _Station station;
  final double size;
  final Color color;
  final int animationDelay;
  final VoidCallback onTap;

  const _StationNode({
    required this.station,
    required this.size,
    required this.color,
    required this.animationDelay,
    required this.onTap,
  });

  @override
  State<_StationNode> createState() => _StationNodeState();
}

class _StationNodeState extends State<_StationNode>
    with TickerProviderStateMixin {
  late AnimationController _entryCtrl;
  late Animation<double> _entryScale;

  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  late AnimationController _pinCtrl;
  late Animation<double> _pinY;

  @override
  void initState() {
    super.initState();

    // Entry spring
    _entryCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _entryScale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _entryCtrl, curve: Curves.elasticOut));
    Future.delayed(Duration(milliseconds: widget.animationDelay),
            () { if (mounted) _entryCtrl.forward(); });

    // Pulse for current badge
    _pulseCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
        lowerBound: 1.0,
        upperBound: 1.25)
      ..repeat(reverse: true);
    _pulse = _pulseCtrl;

    // Floating pin for current
    _pinCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2000),
        lowerBound: -10,
        upperBound: 10)
      ..repeat(reverse: true);
    _pinY = _pinCtrl;
  }

  @override
  void dispose() {
    _entryCtrl.dispose();
    _pulseCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.station;
    final isLocked = s.status == _StationStatus.locked;
    final isCurrent = s.status == _StationStatus.current;

    return ScaleTransition(
      scale: _entryScale,
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: widget.size + 16,
          height: widget.size + 60,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              // Floating map pin
              if (isCurrent)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: AnimatedBuilder(
                    animation: _pinY,
                    builder: (_, __) => Transform.translate(
                      offset: Offset(0, _pinY.value),
                      child: const Center(
                        child: Icon(Icons.location_pin,
                            size: 32, color: Color(0xFFEF4444)),
                      ),
                    ),
                  ),
                ),

              // Main circle
              Positioned(
                bottom: 0,
                left: 8,
                right: 8,
                child: Opacity(
                  opacity: isLocked ? 0.6 : 1.0,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                      boxShadow: [
                        if (isCurrent)
                          BoxShadow(
                              color: widget.color.withValues(alpha: 0.35),
                              blurRadius: 0,
                              spreadRadius: 6)
                        else
                          const BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 12,
                              offset: Offset(0, 4)),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(s.emoji,
                        style:
                        TextStyle(fontSize: widget.size * 0.40)),
                  ),
                ),
              ),

              // Status badge
              Positioned(
                bottom: widget.size - 8,
                right: 4,
                child: _StatusBadge(
                    status: s.status, pulse: _pulse),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final _StationStatus status;
  final Animation<double> pulse;

  const _StatusBadge({required this.status, required this.pulse});

  @override
  Widget build(BuildContext context) {
    if (status == _StationStatus.completed) {
      return Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Color(0x33000000), blurRadius: 4)
            ]),
        child: const Icon(Icons.check_circle_rounded,
            size: 18, color: Color(0xFF6FCF97)),
      );
    }
    if (status == _StationStatus.locked) {
      return Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Color(0x33000000), blurRadius: 4)
            ]),
        child: const Icon(Icons.lock_rounded,
            size: 14, color: Color(0xFF9CA3AF)),
      );
    }
    // current — pulsing red dot
    return ScaleTransition(
      scale: pulse,
      child: Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          color: Color(0xFFEF4444),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: Color(0x80EF4444), blurRadius: 8)
          ],
        ),
      ),
    );
  }
}

// ─── _LegendCard ─────────────────────────────────────────────────────────────

class _LegendCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const items = [
      (Color(0xFF6FCF97), 'Completed'),
      (Color(0xFFF59E0B), 'In Progress'),
      (Color(0xFF9CA3AF), 'Locked'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Legend',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF333333))),
          const SizedBox(height: 12),
          Row(
            children: items
                .map((item) => Expanded(
              child: Row(
                children: [
                  Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                          color: item.$1,
                          shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(item.$2,
                        style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6B7280))),
                  ),
                ],
              ),
            ))
                .toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            '💡 Tap any station to see details and progress',
            style: TextStyle(
                fontSize: 12,
                color: Color(0xFF6B7280),
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}

// ─── _StationBottomSheet ──────────────────────────────────────────────────────

class _StationBottomSheet extends StatefulWidget {
  final _Station station;
  final Color stationColor;
  final VoidCallback onClose;
  final VoidCallback onAction;

  const _StationBottomSheet({
    required this.station,
    required this.stationColor,
    required this.onClose,
    required this.onAction,
  });

  @override
  State<_StationBottomSheet> createState() => _StationBottomSheetState();
}

class _StationBottomSheetState extends State<_StationBottomSheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<Offset> _slide;
  late Animation<double> _bgOpacity;
  late Animation<double> _progressAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _slide = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _bgOpacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _progressAnim = Tween<double>(
        begin: 0,
        end: widget.station.progress / 100)
        .animate(CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.4, 1.0, curve: Curves.easeOut)));
    _ctrl.forward();
  }

  Future<void> _dismiss(VoidCallback then) async {
    await _ctrl.reverse();
    then();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final s = widget.station;
    final isLocked = s.status == _StationStatus.locked;
    final isCompleted = s.status == _StationStatus.completed;

    // Status message
    String statusMsg;
    Color statusBg;
    Color statusTxt;
    if (isCompleted) {
      statusMsg = '🎉 Congratulations! You completed this station!';
      statusBg = const Color(0xFFD1FAE5);
      statusTxt = const Color(0xFF059669);
    } else if (s.status == _StationStatus.current) {
      statusMsg = "🚀 Keep going! You're doing great!";
      statusBg = const Color(0xFFFEF3C7);
      statusTxt = const Color(0xFFD97706);
    } else {
      statusMsg = '🔒 Complete previous stations to unlock this one.';
      statusBg = const Color(0xFFF3F4F6);
      statusTxt = const Color(0xFF6B7280);
    }

    return Stack(
      children: [
        // Blurred backdrop
        FadeTransition(
          opacity: _bgOpacity,
          child: GestureDetector(
            onTap: () => _dismiss(widget.onClose),
            child: Container(color: Colors.black45),
          ),
        ),

        // Bottom sheet
        Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: _slide,
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.70),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius:
                BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 24,
                      offset: Offset(0, -4))
                ],
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                child: Column(
                  children: [
                    // Handle
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5E7EB),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),

                    // Close button
                    Align(
                      alignment: Alignment.topRight,
                      child: GestureDetector(
                        onTap: () => _dismiss(widget.onClose),
                        child: const Icon(Icons.close_rounded,
                            size: 24, color: Color(0xFF6B7280)),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Station icon
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: widget.stationColor,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 24,
                              offset: Offset(0, 8))
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(s.emoji,
                          style: const TextStyle(fontSize: 48)),
                    ),
                    const SizedBox(height: 16),

                    // Name
                    Text(s.name,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF333333),
                        )),
                    const SizedBox(height: 8),

                    // Subtitle
                    Text(s.subtitle,
                        style: const TextStyle(
                            fontSize: 16, color: Color(0xFF6B7280))),
                    const SizedBox(height: 24),

                    // Progress bar (not locked)
                    if (!isLocked) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Progress',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF333333))),
                          Text('${s.progress}%',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: widget.stationColor,
                              )),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AnimatedBuilder(
                        animation: _progressAnim,
                        builder: (_, __) => ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _progressAnim.value,
                            minHeight: 12,
                            backgroundColor: const Color(0xFFE5E7EB),
                            valueColor: AlwaysStoppedAnimation<Color>(
                                widget.stationColor),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],

                    // Status message box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        statusMsg,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: statusTxt,
                          height: 1.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Action button
                    if (!isLocked)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _dismiss(widget.onAction),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.stationColor,
                            foregroundColor: Colors.white,
                            padding:
                            const EdgeInsets.symmetric(vertical: 18),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                          child: Text(
                            isCompleted
                                ? 'Replay Station'
                                : 'Continue Learning',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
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