import 'package:flutter/material.dart';

/// Smooth 60-120fps tab transition keeping constant widget tree depth so Refena / State is never disposed on tab changes.
class YunAnimatedTabStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  final Duration duration;

  const YunAnimatedTabStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 200),
  });

  @override
  State<YunAnimatedTabStack> createState() => _YunAnimatedTabStackState();
}

class _YunAnimatedTabStackState extends State<YunAnimatedTabStack> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _curve;
  int _previousIndex = 0;
  int _currentIndex = 0;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.index;
    _previousIndex = widget.index;
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.fastOutSlowIn,
    );
  }

  @override
  void didUpdateWidget(covariant YunAnimatedTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != _currentIndex) {
      _previousIndex = _currentIndex;
      _direction = widget.index > _currentIndex ? 1 : -1;
      _currentIndex = widget.index;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, _) {
        final t = _curve.value;
        final isTransitioning = t < 1.0 && _previousIndex != _currentIndex;

        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++) _buildChild(i, t, isTransitioning),
          ],
        );
      },
    );
  }

  Widget _buildChild(int i, double t, bool isTransitioning) {
    final isCurrent = i == _currentIndex;
    final isPrevious = isTransitioning && i == _previousIndex;
    final visible = isCurrent || isPrevious;

    final layerChild = RepaintBoundary(
      key: ValueKey<int>(i),
      child: widget.children[i],
    );

    final double opacity;
    final double dx;
    if (isTransitioning && isCurrent) {
      opacity = t.clamp(0.0, 1.0);
      dx = (1.0 - t) * 18.0 * _direction;
    } else if (isTransitioning && isPrevious) {
      opacity = (1.0 - t).clamp(0.0, 1.0);
      dx = -t * 14.0 * _direction;
    } else {
      opacity = 1.0;
      dx = 0.0;
    }

    // Always preserve fixed widget tree depth (Opacity -> Transform -> RepaintBoundary).
    final Widget content = Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: layerChild,
      ),
    );

    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: content,
        ),
      ),
    );
  }
}
