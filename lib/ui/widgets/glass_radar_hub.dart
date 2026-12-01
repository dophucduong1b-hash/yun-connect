import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Hub radar đồng tâm tinh giản kiểu Apple AirDrop (viền mảnh 0.8px, sóng mượt, không gradient).
class GlassRadarHub extends StatefulWidget {
  final IconData icon;
  final bool active;
  final bool pulse;
  final bool loading;
  final double size;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool solidCoreWhenActive;

  const GlassRadarHub({
    super.key,
    required this.icon,
    this.active = true,
    this.pulse = false,
    this.loading = false,
    this.size = 180,
    this.tooltip,
    this.onTap,
    this.solidCoreWhenActive = false,
  });

  @override
  State<GlassRadarHub> createState() => _GlassRadarHubState();
}

class _GlassRadarHubState extends State<GlassRadarHub>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate => widget.pulse && widget.active;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant GlassRadarHub oldWidget) {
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
    final coreOuter = widget.size * 0.52;
    final coreInner = coreOuter * 0.66;
    final iconSize = coreInner * 0.46;
    final canvasSize = widget.size * 1.14;

    final bool isDark = AppColors.isDark(context);
    final bool useSolidBlue = widget.active && widget.solidCoreWhenActive;
    final primaryColor = AppColors.primaryOf(context);
    final iconBlueColor = AppColors.iconBlueOf(context);
    final ringFillColor = AppColors.ringFillOf(context);
    final ringBorderColor = AppColors.ringBorderOf(context);

    Widget core = Container(
      width: coreOuter,
      height: coreOuter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: useSolidBlue ? primaryColor : AppColors.surfaceStrongOf(context),
        border: Border.all(color: AppColors.borderOf(context), width: 0.75),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowOf(context),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          if (!isDark)
            const BoxShadow(
              color: AppColors.shadowAmbient,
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
          splashColor: const Color(0x18007AFF),
          child: Center(
            child: Container(
              width: coreInner,
              height: coreInner,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: useSolidBlue
                    ? Colors.white.withValues(alpha: 0.2)
                    : widget.active
                        ? AppColors.primarySoftOf(context)
                        : AppColors.navTrackOf(context),
              ),
              child: Center(
                child: widget.loading
                    ? SizedBox(
                        width: iconSize * 0.72,
                        height: iconSize * 0.72,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: useSolidBlue ? Colors.white : iconBlueColor,
                        ),
                      )
                    : Icon(
                        widget.icon,
                        size: iconSize,
                        color: useSolidBlue
                            ? Colors.white
                            : widget.active
                                ? iconBlueColor
                                : AppColors.textMutedOf(context),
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
              color: widget.active
                  ? ringFillColor
                  : (isDark
                      ? const Color(0xFF101624)
                      : const Color(0xFFFAFAFC)),
              border: Border.all(
                color: widget.active
                    ? ringBorderColor
                    : AppColors.borderOf(context),
                width: 0.8,
              ),
            ),
          ),
          Container(
            width: midSize,
            height: midSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.active
                  ? ringFillColor
                  : (isDark
                      ? const Color(0xFF12192A)
                      : const Color(0xFFFCFCFE)),
              border: Border.all(
                color: widget.active
                    ? ringBorderColor
                    : AppColors.borderOf(context),
                width: 0.8,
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

      final fillAlpha = fade * fade * 0.05;
      if (fillAlpha > 0.002) {
        final fillPaint = Paint()
          ..color = waveColor.withValues(alpha: fillAlpha)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(center, radius, fillPaint);
      }

      final strokeAlpha = fade * 0.28;
      if (strokeAlpha > 0.005) {
        final strokePaint = Paint()
          ..color = waveColor.withValues(alpha: strokeAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawCircle(center, radius, strokePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarWavesPainter oldDelegate) {
    return oldDelegate.minRadius != minRadius ||
        oldDelegate.maxRadius != maxRadius ||
        oldDelegate.waveColor != waveColor;
  }
}
