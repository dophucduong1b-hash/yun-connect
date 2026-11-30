import 'package:flutter/material.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';

/// Pulsing concentric radar hub for the Receive tab (flat white/navy + crisp blue rings, zero gradients).
class YunRadarHub extends StatefulWidget {
  final IconData icon;
  final bool active;
  final bool pulse;
  final bool loading;
  final double size;
  final String? tooltip;
  final VoidCallback? onTap;

  const YunRadarHub({
    super.key,
    required this.icon,
    this.active = true,
    this.pulse = false,
    this.loading = false,
    this.size = 188,
    this.tooltip,
    this.onTap,
  });

  @override
  State<YunRadarHub> createState() => _YunRadarHubState();
}

class _YunRadarHubState extends State<YunRadarHub> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate => widget.pulse && widget.active;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant YunRadarHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!_shouldAnimate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outerSize = widget.size;
    final midSize = widget.size * 0.74;
    final coreOuter = widget.size * 0.54;
    final coreInner = coreOuter * 0.64;
    final iconSize = coreInner * 0.48;
    final canvasSize = widget.size * 1.16;

    final isDark = YunColors.isDark(context);
    final primaryColor = YunColors.primaryOf(context);
    final iconBlueColor = YunColors.iconBlueOf(context);
    final ringFillColor = YunColors.ringFillOf(context);
    final ringBorderColor = YunColors.ringBorderOf(context);

    Widget core = Container(
      width: coreOuter,
      height: coreOuter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: YunColors.surfaceStrongOf(context),
        border: Border.all(color: YunColors.borderOf(context), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: YunColors.shadowOf(context),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
          if (!isDark)
            const BoxShadow(
              color: YunColors.shadowAmbient,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          customBorder: const CircleBorder(),
          splashColor: const Color(0x1F1F6FEB),
          child: Center(
            child: Container(
              width: coreInner,
              height: coreInner,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.active ? YunColors.primarySoftOf(context) : YunColors.navTrackOf(context),
              ),
              child: Center(
                child: widget.loading
                    ? SizedBox(
                        width: iconSize * 0.72,
                        height: iconSize * 0.72,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: iconBlueColor,
                        ),
                      )
                    : Icon(
                        widget.icon,
                        size: iconSize,
                        color: widget.active ? iconBlueColor : YunColors.textMutedOf(context),
                      ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      core = Tooltip(message: widget.tooltip!, child: core);
    }

    return SizedBox(
      width: canvasSize,
      height: canvasSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: outerSize,
            height: outerSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.active ? ringFillColor : (isDark ? const Color(0xFF131D30) : const Color(0xFFF7F9FC)),
              border: Border.all(
                color: widget.active ? ringBorderColor : (isDark ? const Color(0xFF23324D) : const Color(0xFFE5EAF2)),
                width: 1.0,
              ),
            ),
          ),
          Container(
            width: midSize,
            height: midSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.active ? ringFillColor : (isDark ? const Color(0xFF152035) : const Color(0xFFF9FBFD)),
              border: Border.all(
                color: widget.active ? ringBorderColor : (isDark ? const Color(0xFF263652) : const Color(0xFFEAEFF6)),
                width: 1.0,
              ),
            ),
          ),
          if (_shouldAnimate)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _RadarWavesPainter(
                      animation: _controller,
                      minRadius: coreOuter * 0.50,
                      maxRadius: canvasSize * 0.49,
                      waveColor: primaryColor,
                    ),
                  ),
                ),
              ),
            ),
          core,
        ],
      ),
    );
  }
}

class _RadarWavesPainter extends CustomPainter {
  final Animation<double> animation;
  final double minRadius;
  final double maxRadius;
  final Color waveColor;

  _RadarWavesPainter({
    required this.animation,
    required this.minRadius,
    required this.maxRadius,
    required this.waveColor,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final t = animation.value;

    const waveCount = 3;
    for (var i = 0; i < waveCount; i++) {
      final rawPhase = (t + i / waveCount) % 1.0;
      final eased = Curves.easeOut.transform(rawPhase);
      final radius = minRadius + (maxRadius - minRadius) * eased;
      final fade = 1.0 - rawPhase;

      final fillAlpha = fade * fade * 0.08;
      if (fillAlpha > 0.002) {
        final fillPaint = Paint()
          ..color = waveColor.withValues(alpha: fillAlpha)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(center, radius, fillPaint);
      }

      final strokeAlpha = fade * 0.34;
      if (strokeAlpha > 0.005) {
        final strokePaint = Paint()
          ..color = waveColor.withValues(alpha: strokeAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawCircle(center, radius, strokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarWavesPainter oldDelegate) {
    return oldDelegate.minRadius != minRadius || oldDelegate.maxRadius != maxRadius || oldDelegate.waveColor != waveColor;
  }
}
