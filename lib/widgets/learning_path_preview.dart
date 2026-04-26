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
        _buildMap(),
        const SizedBox(height: 12),
        Text(
          '🗺️ Tap a station to explore!',
          style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildMap() {
    return Container(
      height: 240,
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
        child: Stack(
          children: [
            // SVG-style dotted path lines
            CustomPaint(
              size: const Size(double.infinity, 240),
              painter: _PathPainter(),
            ),

            // Station 1: Letter Match — top left (completed)
            _station(
              left: 0.05,
              top: 0.08,
              emoji: '🎯',
              label: 'Letter Match',
              sublabel: '100%',
              status: 'completed',
              id: 'letter-match',
            ),

            // Station 2: Camp — top center (current)
            _station(
              left: 0.38,
              top: 0.05,
              emoji: '⛺',
              label: 'Camp',
              sublabel: 'In Progress',
              status: 'current',
              id: 'camp',
              showPin: true,
            ),

            // Station 3: Peak — top right (locked)
            _station(
              right: 0.05,
              top: 0.08,
              emoji: '⛰️',
              label: 'Peak',
              sublabel: 'LOCKED',
              status: 'locked',
              id: 'peak',
            ),

            // Station 4: Color Splash — bottom left (completed)
            _station(
              left: 0.18,
              bottom: 0.12,
              emoji: '🎨',
              label: 'Color Splash',
              sublabel: '95%',
              status: 'completed',
              id: 'color-splash',
            ),

            // Station 5: Sound Hunt — bottom right (locked)
            _station(
              right: 0.15,
              bottom: 0.12,
              emoji: '🎵',
              label: 'Sound Hunt',
              sublabel: 'LOCKED',
              status: 'locked',
              id: 'sound-hunt',
            ),
          ],
        ),
      ),
    );
  }

  Widget _station({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required String emoji,
    required String label,
    required String sublabel,
    required String status,
    required String id,
    bool showPin = false,
  }) {
    Color borderColor;
    Color sublabelColor;
    Widget? badge;
    double opacity = 1.0;

    switch (status) {
      case 'completed':
        borderColor = const Color(0xFF6FCF97);
        sublabelColor = const Color(0xFF6FCF97);
        badge = Container(
          width: 22,
          height: 22,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.check_circle, color: Color(0xFF6FCF97), size: 20),
        );
        break;
      case 'current':
        borderColor = const Color(0xFFF59E0B);
        sublabelColor = const Color(0xFFF59E0B);
        break;
      case 'locked':
      default:
        borderColor = const Color(0xFF9CA3AF);
        sublabelColor = const Color(0xFF9CA3AF);
        opacity = 0.7;
        badge = Container(
          width: 22,
          height: 22,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.lock, color: Color(0xFF9CA3AF), size: 16),
        );
        break;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Positioned(
          left: left != null
              ? MediaQuery.of(context).size.width * left
              : null,
          right: right != null
              ? MediaQuery.of(context).size.width * right
              : null,
          top: top != null ? 240 * top : null,
          bottom: bottom != null ? 240 * bottom : null,
          child: Opacity(
            opacity: opacity,
            child: GestureDetector(
              onTap: () => widget.onStationClick?.call(id, status),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Bouncing pin for current station
                  if (showPin)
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
                    width: 85,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor, width: 3),
                      boxShadow: status == 'current'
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
                        Text(emoji, style: const TextStyle(fontSize: 28)),
                        const SizedBox(height: 4),
                        Text(
                          label,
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
                          sublabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: sublabelColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Badge (check or lock)
                  if (badge != null)
                    Positioned(
                      top: -4,
                      right: -4,
                      child: badge,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// Dotted path painter
class _PathPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC5D9E8)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path1 = Path()
      ..moveTo(size.width * 0.25, size.height * 0.30)
      ..quadraticBezierTo(
          size.width * 0.25, size.height * 0.50, size.width * 0.35, size.height * 0.60);

    final path2 = Path()
      ..moveTo(size.width * 0.45, size.height * 0.28)
      ..quadraticBezierTo(
          size.width * 0.50, size.height * 0.23, size.width * 0.50, size.height * 0.40);

    final path3 = Path()
      ..moveTo(size.width * 0.60, size.height * 0.28)
      ..quadraticBezierTo(
          size.width * 0.70, size.height * 0.25, size.width * 0.78, size.height * 0.28);

    _drawDashedPath(canvas, path1, paint);
    _drawDashedPath(canvas, path2, paint);
    _drawDashedPath(canvas, path3, paint);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    const dashWidth = 4.0;
    const dashSpace = 5.0;
    double distance = 0;

    for (final metric in path.computeMetrics()) {
      while (distance < metric.length) {
        final start = distance;
        final end = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        distance += dashWidth + dashSpace;
      }
      distance = 0;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}