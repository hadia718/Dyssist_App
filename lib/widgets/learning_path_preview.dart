import 'package:flutter/material.dart';

class LearningPathPreview extends StatefulWidget {
  final Function(String, String)? onStationClick;

  const LearningPathPreview({super.key, this.onStationClick});

  @override
  State<LearningPathPreview> createState() => _LearningPathPreviewState();
}

class _LearningPathPreviewState extends State<LearningPathPreview>
    with SingleTickerProviderStateMixin {
  late AnimationController _bounceController;
  late Animation<double> _bounceAnim;

  final List<Map<String, dynamic>> _stations = [
    {'id': 'letter-match', 'name': 'Letter Match', 'emoji': '🎯', 'status': 'completed', 'sublabel': '100%'},
    {'id': 'color-splash', 'name': 'Color Splash', 'emoji': '🎨', 'status': 'completed', 'sublabel': '95%'},
    {'id': 'camp', 'name': 'Camp', 'emoji': '⛺', 'status': 'current', 'sublabel': 'In Progress'},
    {'id': 'sound-hunt', 'name': 'Sound Hunt', 'emoji': '🎵', 'status': 'locked', 'sublabel': 'LOCKED'},
  ];

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _bounceAnim = Tween<double>(begin: 0, end: -8).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF0F9F4), Color(0xFFE8F4FD)],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (int i = 0; i < _stations.length; i++) ...[
                    _buildStationCard(_stations[i]),
                    if (i < _stations.length - 1) _buildConnector(),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          '🗺️ Tap a station to explore!',
          style: TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildConnector() {
    return SizedBox(
      width: 40,
      child: CustomPaint(
        size: const Size(40, 2),
        painter: _DashedLinePainter(),
      ),
    );
  }

  Widget _buildStationCard(Map<String, dynamic> station) {
    final status = station['status'] as String;
    final isCurrent = status == 'current';
    final isCompleted = status == 'completed';
    final isLocked = status == 'locked';

    Color borderColor;
    Color sublabelColor;

    switch (status) {
      case 'completed':
        borderColor = const Color(0xFF6FCF97);
        sublabelColor = const Color(0xFF6FCF97);
        break;
      case 'current':
        borderColor = const Color(0xFFF59E0B);
        sublabelColor = const Color(0xFFF59E0B);
        break;
      default:
        borderColor = const Color(0xFF9CA3AF);
        sublabelColor = const Color(0xFF9CA3AF);
        break;
    }

    return GestureDetector(
      onTap: () => widget.onStationClick?.call(station['id'], status),
      child: Opacity(
        opacity: isLocked ? 0.7 : 1.0,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Bouncing pin for current
            if (isCurrent)
              Positioned(
                top: -28,
                left: 0,
                right: 0,
                child: AnimatedBuilder(
                  animation: _bounceAnim,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, _bounceAnim.value),
                    child: const Center(
                      child: Icon(
                        Icons.location_pin,
                        color: Color(0xFFFF6B6B),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),

            // Card
            Container(
              width: 90,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 3),
                boxShadow: isCurrent
                    ? [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withOpacity(0.25),
                    blurRadius: 0,
                    spreadRadius: 4,
                  ),
                ]
                    : [],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(station['emoji'], style: const TextStyle(fontSize: 28)),
                  const SizedBox(height: 4),
                  Text(
                    station['name'],
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF333333),
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    station['sublabel'],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: sublabelColor,
                    ),
                  ),
                ],
              ),
            ),

            // Badge
            if (isCompleted)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.check_circle,
                      color: Color(0xFF6FCF97), size: 20),
                ),
              ),

            if (isLocked)
              Positioned(
                top: -4,
                right: -4,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.lock,
                      color: Color(0xFF9CA3AF), size: 16),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC5D9E8)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    double x = 0;
    const dashWidth = 4.0;
    const dashSpace = 4.0;

    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashWidth, 0), paint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}