import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class AnimatedActionButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double hoverZoom;
  final double pulse;

  const AnimatedActionButton({
    super.key,
    required this.child,
    required this.onTap,
    this.hoverZoom = 0.07,
    this.pulse = 0.08,
  });

  @override
  State<AnimatedActionButton> createState() => _AnimatedActionButtonState();
}

class _AnimatedActionButtonState extends State<AnimatedActionButton>
    with TickerProviderStateMixin {
  late final AnimationController _hover;
  late final AnimationController _down;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _hover = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _down = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _hover.dispose();
    _down.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => _hover.forward(),
    onExit: (_) => _hover.reverse(),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _down.forward(),
      onTapUp: (_) => _down.reverse(),
      onTapCancel: () => _down.reverse(),
      onTap: () {
        _pulse.forward(from: 0);
        widget.onTap();
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([_hover, _down, _pulse]),
        builder: (context, child) {
          final hover = Curves.easeOutCubic.transform(_hover.value);
          final pressed = Curves.easeOut.transform(_down.value);
          final pulse = math.sin(math.pi * _pulse.value);
          final scale =
              1 +
              widget.hoverZoom * hover -
              0.04 * pressed +
              widget.pulse * pulse;
          return Transform.scale(scale: scale, child: child);
        },
        child: widget.child,
      ),
    ),
  );
}
