import 'package:flutter/material.dart';

/// Lays [child] out at the full available width and, only if it ends up
/// taller than the space it has, scales it down to fit. For fixed-size
/// boxes (grid tiles, cards with a set height) so large text sizes on small
/// screens shrink the content instead of overflowing it.
class ShrinkToFit extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry alignment;

  const ShrinkToFit({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
          return child;
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: SizedBox(width: constraints.maxWidth, child: child),
        );
      },
    );
  }
}
