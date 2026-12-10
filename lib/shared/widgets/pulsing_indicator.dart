import 'package:flutter/material.dart';

/// A premium pulsing indicator that uses a subtle scale and opacity animation
/// to display live or active status without layout shifts.
class PulsingIndicator extends StatefulWidget {
  const PulsingIndicator({
    required this.color,
    this.size = 8.0,
    this.pulseScale = 2.2,
    super.key,
  });

  final Color color;
  final double size;
  final double pulseScale;

  @override
  State<PulsingIndicator> createState() => _PulsingIndicatorState();
}

class _PulsingIndicatorState extends State<PulsingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double pulseSize = widget.size * widget.pulseScale;
    return SizedBox(
      width: pulseSize,
      height: pulseSize,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              // Outer pulsing halo
              Transform.scale(
                scale: 1.0 + (_controller.value * (widget.pulseScale - 1.0)),
                child: Opacity(
                  opacity: (1.0 - _controller.value).clamp(0.0, 1.0),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              // Inner solid dot with glowing shadow
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.4),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
