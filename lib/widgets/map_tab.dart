// lib/widgets/map_tab.dart

import 'package:flutter/material.dart';
import 'learn_tab.dart' show Activity, Difficulty;
import 'activity_player_screen_overlay.dart'; // wired up when ActivityPlayerOverlay.tsx is converted

// ─── Data Model ──────────────────────────────────────────────────────────────

enum StationStatus { completed, current, locked }

class Station {
  final int id;
  final String name;
  final String subtitle;
  final String emoji;
  final StationStatus status;
  final int progress; // 0-100
  final int points;

  const Station({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.emoji,
    required this.status,
    required this.progress,
    this.points = 50,
  });
}

// ─── MapTabView ───────────────────────────────────────────────────────────────

class MapTabView extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onOpenAI;

  const MapTabView({super.key, this.onBack, this.onOpenAI});

  @override
  State<MapTabView> createState() => _MapTabViewState();
}

class _MapTabViewState extends State<MapTabView> {
  Station? _selectedStation;
  Station? _playingStation;

  static const List<Station> _stations = [
    Station(id: 1, name: 'Letter Match',  subtitle: 'Learn Your ABCs',         emoji: '🎯', status: StationStatus.completed, progress: 100, points: 50),
    Station(id: 2, name: 'Color Splash',  subtitle: 'Visual Recognition',       emoji: '🎨', status: StationStatus.completed, progress: 95,  points: 65),
    Station(id: 3, name: 'Camp',          subtitle: 'Reading Skills',            emoji: '⛺', status: StationStatus.current,   progress: 45,  points: 75),
    Station(id: 4, name: 'Sound Hunt',    subtitle: 'Phonics Practice',          emoji: '🎵', status: StationStatus.locked,    progress: 0,   points: 60),
    Station(id: 5, name: 'Peak',          subtitle: 'Spelling Challenge',        emoji: '⛰️', status: StationStatus.locked,    progress: 0,   points: 85),
    Station(id: 6, name: 'Word Forest',   subtitle: 'Vocabulary Builder',        emoji: '🌲', status: StationStatus.locked,    progress: 0,   points: 90),
    Station(id: 7, name: 'Story Island',  subtitle: 'Reading Comprehension',     emoji: '🏝️', status: StationStatus.locked,    progress: 0,   points: 100),
    Station(id: 8, name: 'Castle',        subtitle: 'Master Level',              emoji: '🏰', status: StationStatus.locked,    progress: 0,   points: 120),
  ];

  // ── Helpers ────────────────────────────────────────────────────────────────

  Color _stationColor(StationStatus s) {
    switch (s) {
      case StationStatus.completed: return const Color(0xFF6FCF97);
      case StationStatus.current:   return const Color(0xFFF59E0B);
      case StationStatus.locked:    return const Color(0xFF9CA3AF);
    }
  }

  // Convert Station → Activity shell for ActivityPlayerOverlay
  Activity _toActivity(Station s) => Activity(
    id: s.id,
    title: s.name,
    category: 'Map',
    emoji: s.emoji,
    duration: '—',
    points: s.points,
    difficulty: Difficulty.easy,
    isLocked: false,
    color: _stationColor(s.status),
  );

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          color: const Color(0xFFF8F9FC),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back button
                if (widget.onBack != null) ...[
                  _BackButton(onBack: widget.onBack!),
                  const SizedBox(height: 4),
                ],

                // Progress summary card
                _ProgressCard(stations: _stations),
                const SizedBox(height: 32),

                // Winding path + station nodes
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

        // Station detail modal
        if (_selectedStation != null)
          _StationModal(
            station: _selectedStation!,
            stationColor: _stationColor(_selectedStation!.status),
            onClose: () => setState(() => _selectedStation = null),
            onPlay: () {
              final s = _selectedStation!;
              setState(() {
                _selectedStation = null;
                _playingStation = s;
              });
            },
          ),

        // Activity player overlay
        if (_playingStation != null)
          ActivityPlayerOverlay(
            activity: _toActivity(_playingStation!),
            onClose: () => setState(() => _playingStation = null),
            onComplete: () => setState(() => _playingStation = null),
            onOpenAI: widget.onOpenAI,
          ),
      ],
    );
  }
}

// ─── _BackButton ──────────────────────────────────────────────────────────────

class _BackButton extends StatelessWidget {
  final VoidCallback onBack;
  const _BackButton({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onBack,
      icon: const Icon(Icons.arrow_back_ios_new_rounded,
          size: 18, color: Color(0xFF6366F1)),
      label: const Text('Back',
          style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6366F1))),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

// ─── _ProgressCard ────────────────────────────────────────────────────────────

class _ProgressCard extends StatefulWidget {
  final List<Station> stations;
  const _ProgressCard({required this.stations});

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
    _opacity =
        Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final completed = widget.stations
        .where((s) => s.status == StationStatus.completed)
        .length;
    final total = widget.stations.length;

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
                  offset: Offset(0, 4))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your Progress',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Completed',
                          style: TextStyle(
                              fontSize: 14,
                              color: Colors.white,
                              height: 1.4)),
                      Text('$completed/$total',
                          style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                    ],
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: completed / total,
                        minHeight: 12,
                        backgroundColor: Colors.white.withOpacity(0.3),
                        valueColor:
                        const AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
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

// ─── _MapCanvas ───────────────────────────────────────────────────────────────
// Renders the winding dashed path + alternating station nodes.

class _MapCanvas extends StatelessWidget {
  final List<Station> stations;
  final Color Function(StationStatus) stationColor;
  final void Function(Station) onTap;

  const _MapCanvas({
    required this.stations,
    required this.stationColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const double nodeSize = 80;
    const double rowHeight = 110;
    final double totalHeight = stations.length * rowHeight + 40;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        children: [
          // Dashed winding path
          Positioned.fill(
            child: CustomPaint(painter: _PathPainter(count: stations.length, rowHeight: rowHeight)),
          ),

          // Station nodes
          ...stations.asMap().entries.map((e) {
            final index = e.key;
            final station = e.value;
            final isLeft = index % 2 == 0;
            final top = 10.0 + index * rowHeight;

            return Positioned(
              top: top,
              left: isLeft
                  ? MediaQuery.of(context).size.width * 0.20 - nodeSize / 2 - 16
                  : MediaQuery.of(context).size.width * 0.60 - nodeSize / 2 - 16,
              child: _StationNode(
                station: station,
                size: nodeSize,
                color: stationColor(station.status),
                animationDelay: 150 + index * 80,
                onTap: () => onTap(station),
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ─── _PathPainter ─────────────────────────────────────────────────────────────

class _PathPainter extends CustomPainter {
  final int count;
  final double rowHeight;

  const _PathPainter({required this.count, required this.rowHeight});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC5D9E8)
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final cx = size.width / 2;

    path.moveTo(cx, 50);
    for (int i = 0; i < count - 1; i++) {
      final y1 = 50.0 + i * rowHeight;
      final y2 = y1 + rowHeight;
      final cp = i % 2 == 0 ? cx - 60 : cx + 60;
      path.quadraticBezierTo(cp, (y1 + y2) / 2, cx, y2);
    }

    // Dashed effect
    final dashPaint = Paint()
      ..color = const Color(0xFFC5D9E8)
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    _drawDashedPath(canvas, path, dashPaint, dashLength: 16, gapLength: 12);
  }

  void _drawDashedPath(
      Canvas canvas, Path path, Paint paint,
      {required double dashLength, required double gapLength}) {
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double distance = 0;
      bool draw = true;
      while (distance < metric.length) {
        final len = draw ? dashLength : gapLength;
        if (draw) {
          canvas.drawPath(
            metric.extractPath(distance, distance + len),
            paint,
          );
        }
        distance += len;
        draw = !draw;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── _StationNode ─────────────────────────────────────────────────────────────

class _StationNode extends StatefulWidget {
  final Station station;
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
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  // Separate pulse controller for 'current' status
  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();

    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _scale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    Future.delayed(Duration(milliseconds: widget.animationDelay),
            () { if (mounted) _ctrl.forward(); });

    _pulseCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1500),
        lowerBound: 1.0,
        upperBound: 1.2)
      ..repeat(reverse: true);
    _pulse = _pulseCtrl;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.station;
    final isLocked = s.status == StationStatus.locked;
    final isCurrent = s.status == StationStatus.current;

    return ScaleTransition(
      scale: _scale,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Floating pin above current station
            if (isCurrent)
              Positioned(
                top: -44,
                left: 0,
                right: 0,
                child: ScaleTransition(
                  scale: _pulse,
                  child: const Center(
                    child: Icon(Icons.location_pin,
                        size: 36, color: Color(0xFFFF6B6B)),
                  ),
                ),
              ),

            // Main circle
            Opacity(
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
                          color: widget.color.withOpacity(0.4),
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
                    style: TextStyle(fontSize: widget.size * 0.38)),
              ),
            ),

            // Status badge (top-right)
            Positioned(
              top: -4,
              right: -4,
              child: _StatusBadge(status: s.status),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _StatusBadge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatefulWidget {
  final StationStatus status;
  const _StatusBadge({required this.status});

  @override
  State<_StatusBadge> createState() => _StatusBadgeState();
}

class _StatusBadgeState extends State<_StatusBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    if (widget.status == StationStatus.current) {
      _ctrl = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1500),
          lowerBound: 1.0,
          upperBound: 1.25)
        ..repeat(reverse: true);
      _scale = _ctrl;
    } else {
      _ctrl = AnimationController(vsync: this);
      _scale = const AlwaysStoppedAnimation(1.0);
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: widget.status == StationStatus.current
              ? const Color(0xFFEF4444)
              : Colors.white,
          shape: BoxShape.circle,
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 4)
          ],
        ),
        child: widget.status == StationStatus.completed
            ? const Icon(Icons.check_circle_rounded,
            size: 18, color: Color(0xFF6FCF97))
            : widget.status == StationStatus.locked
            ? const Icon(Icons.lock_rounded,
            size: 14, color: Color(0xFF9CA3AF))
            : const SizedBox.shrink(), // red dot for current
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
          BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('🗺️ Legend',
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
                        color: item.$1, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(item.$2,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7280))),
                  ),
                ],
              ),
            ))
                .toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            '💡 Tap any station to see details',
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

// ─── _StationModal ────────────────────────────────────────────────────────────

class _StationModal extends StatefulWidget {
  final Station station;
  final Color stationColor;
  final VoidCallback onClose;
  final VoidCallback onPlay;

  const _StationModal({
    required this.station,
    required this.stationColor,
    required this.onClose,
    required this.onPlay,
  });

  @override
  State<_StationModal> createState() => _StationModalState();
}

class _StationModalState extends State<_StationModal>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _opacity =
        Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _scale =
        Tween<double>(begin: 0.9, end: 1).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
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
    final isLocked = s.status == StationStatus.locked;
    final isCompleted = s.status == StationStatus.completed;

    return FadeTransition(
      opacity: _opacity,
      child: GestureDetector(
        onTap: () => _dismiss(widget.onClose),
        child: Container(
          color: Colors.black54,
          alignment: Alignment.center,
          child: ScaleTransition(
            scale: _scale,
            child: GestureDetector(
              onTap: () {}, // absorb taps
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x4D000000),
                        blurRadius: 60,
                        offset: Offset(0, 20))
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: widget.stationColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 5),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 16,
                              offset: Offset(0, 4))
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(s.emoji,
                          style: const TextStyle(fontSize: 46)),
                    ),
                    const SizedBox(height: 16),

                    // Name
                    Text(s.name,
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF333333))),
                    const SizedBox(height: 6),
                    Text(s.subtitle,
                        style: const TextStyle(
                            fontSize: 15, color: Color(0xFF6B7280))),
                    const SizedBox(height: 20),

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
                                  fontWeight: FontWeight.w600,
                                  color: widget.stationColor)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: s.progress / 100,
                          minHeight: 10,
                          backgroundColor: const Color(0xFFE5E7EB),
                          valueColor: AlwaysStoppedAnimation<Color>(
                              widget.stationColor),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Status badge
                    _StatusChip(status: s.status, color: widget.stationColor),
                    const SizedBox(height: 20),

                    // Play button
                    if (!isLocked)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _dismiss(widget.onPlay),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isCompleted
                                ? const Color(0xFF6FCF97)
                                : const Color(0xFF6366F1),
                            foregroundColor: Colors.white,
                            padding:
                            const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            isCompleted ? '🎯  PLAY AGAIN' : '▶️  PLAY NOW',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── _StatusChip ─────────────────────────────────────────────────────────────

class _StatusChip extends StatelessWidget {
  final StationStatus status;
  final Color color;
  const _StatusChip({required this.status, required this.color});

  @override
  Widget build(BuildContext context) {
    late IconData icon;
    late String label;
    late Color bg;

    switch (status) {
      case StationStatus.completed:
        icon = Icons.check_circle_rounded;
        label = 'Completed!';
        bg = const Color(0xFFF0FDF4);
      case StationStatus.current:
        icon = Icons.star_rounded;
        label = 'In Progress';
        bg = const Color(0xFFFFF5E6);
      case StationStatus.locked:
        icon = Icons.lock_rounded;
        label = 'Locked';
        bg = const Color(0xFFF3F4F6);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }
}