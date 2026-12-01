import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/path_sanitizer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/device_info.dart';
import '../../models/device_type.dart';
import '../../models/transfer/transfer_models.dart';
import '../../providers/app_providers.dart';
import '../../providers/transfer_providers.dart';
import '../theme/app_theme.dart';
import 'glass_container.dart';

/// Màn hình radar quỹ đạo 4 vòng đồng tâm chuẩn YunConnect.html:
/// - Tâm: vòng tròn trắng nâng khối chứa vòng #E3EEFF + icon thiết bị (#2F7DF6)
/// - Ngay dưới tâm: badge hàng đợi gọn ("3 mục · 2,4 GB")
/// - Xung quanh: các thiết bị LAN cùng vòng tiến độ #1F6FEB (4dp) + % (#1D63D8) trực tiếp khi truyền.
/// Tuyệt đối không dùng gradient.
class RadarDeviceOrbit extends StatefulWidget {
  final List<DiscoveredDevice> devices;
  final DeviceType selfDeviceType;
  final bool isScanning;
  final SendQueueState queue;
  final TransferProgress? activeSendProgress;
  final VoidCallback onRefresh;
  final ValueChanged<DeviceInfo> onTapDevice;
  final VoidCallback onTapQueue;
  final VoidCallback onClearQueue;
  final VoidCallback onEnterIp;

  const RadarDeviceOrbit({
    super.key,
    required this.devices,
    required this.selfDeviceType,
    required this.isScanning,
    required this.queue,
    required this.activeSendProgress,
    required this.onRefresh,
    required this.onTapDevice,
    required this.onTapQueue,
    required this.onClearQueue,
    required this.onEnterIp,
  });

  @override
  State<RadarDeviceOrbit> createState() => _RadarDeviceOrbitState();
}

class _RadarDeviceOrbitState extends State<RadarDeviceOrbit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    if (widget.isScanning) {
      _scanController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant RadarDeviceOrbit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanning && !_scanController.isAnimating) {
      _scanController.repeat();
    } else if (!widget.isScanning && _scanController.isAnimating) {
      _scanController.stop();
      _scanController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availW = constraints.maxWidth;
        final availH = constraints.maxHeight;
        final compact = availW < 460 || availH < 430;

        final hasEmptyFooter = widget.devices.isEmpty;
        final hasOverflowFooter = widget.devices.length > 8;
        final footerReserve = hasEmptyFooter
            ? (compact ? 94.0 : 104.0)
            : (hasOverflowFooter ? 46.0 : 0.0);

        final centerOrbSize = compact ? 80.0 : 98.0;
        final nodeOrbSize = compact ? 60.0 : 74.0;
        final progressRingSize = nodeOrbSize + (compact ? 14.0 : 16.0);
        final labelHalfW = compact ? 52.0 : 68.0;
        const labelHeight = 42.0;

        final maxRadarH = math.max(196.0, availH - footerReserve);
        final outerDiameter = math
            .min(availW * (compact ? 0.88 : 0.66), maxRadarH * 0.90)
            .clamp(210.0, 410.0);
        final ring2 = outerDiameter * 0.78;
        final ring3 = outerDiameter * 0.55;
        final ring4 = outerDiameter * 0.34;

        final radarBoxH = hasEmptyFooter
            ? math.min(maxRadarH, outerDiameter + 18.0)
            : maxRadarH;

        final maxHorizR = math.max(66.0, availW / 2 - labelHalfW - 4);
        final maxVertR = math.max(
          66.0,
          radarBoxH / 2 - nodeOrbSize / 2 - labelHeight - 6,
        );
        final orbitRadius = math
            .min(outerDiameter * 0.49, math.min(maxHorizR, maxVertR))
            .clamp(74.0, 198.0);

        final centerX = availW / 2;
        final centerY = radarBoxH / 2;

        final visibleDevices = widget.devices.take(8).toList(growable: false);
        final overflowCount = widget.devices.length - visibleDevices.length;
        final angles = _anglesForCount(visibleDevices.length);
        final radialScales = _radialScalesForCount(visibleDevices.length);

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: availW,
              height: radarBoxH,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // 4 vòng đồng tâm giống hệt YunConnect.html
                  Positioned(
                    left: centerX - outerDiameter / 2,
                    top: centerY - outerDiameter / 2,
                    child: _ConcentricRing(diameter: outerDiameter),
                  ),
                  Positioned(
                    left: centerX - ring2 / 2,
                    top: centerY - ring2 / 2,
                    child: _ConcentricRing(diameter: ring2),
                  ),
                  Positioned(
                    left: centerX - ring3 / 2,
                    top: centerY - ring3 / 2,
                    child: _ConcentricRing(diameter: ring3),
                  ),
                  Positioned(
                    left: centerX - ring4 / 2,
                    top: centerY - ring4 / 2,
                    child: _ConcentricRing(diameter: ring4),
                  ),
                  if (widget.isScanning)
                    Positioned(
                      left: centerX - outerDiameter * 0.55,
                      top: centerY - outerDiameter * 0.55,
                      width: outerDiameter * 1.10,
                      height: outerDiameter * 1.10,
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _OrbitScanPainter(
                              animation: _scanController,
                              minRadius: centerOrbSize * 0.52,
                              maxRadius: outerDiameter * 0.52,
                              waveColor: AppColors.primaryOf(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Thiết bị trung tâm
                  Positioned(
                    left: centerX - centerOrbSize / 2,
                    top: centerY - centerOrbSize / 2,
                    child: _CenterSelfOrb(
                      size: centerOrbSize,
                      deviceType: widget.selfDeviceType,
                      isScanning: widget.isScanning,
                      tooltip: l10n.refresh,
                      onTap: widget.isScanning ? null : widget.onRefresh,
                    ),
                  ),
                  // Viên thuốc hàng đợi ngay dưới thiết bị trung tâm
                  if (widget.queue.isNotEmpty)
                    Positioned(
                      left: centerX - 110,
                      top: centerY + centerOrbSize / 2 + 12,
                      width: 220,
                      child: Center(
                        child: _OrbitQueuePill(
                          queue: widget.queue,
                          onTap: widget.onTapQueue,
                          onClear: widget.onClearQueue,
                        ),
                      ),
                    ),
                  // Các thiết bị LAN xung quanh vòng tròn
                  for (var i = 0; i < visibleDevices.length; i++)
                    _buildOrbitNode(
                      device: visibleDevices[i],
                      angleDeg: angles[i],
                      radius: orbitRadius * radialScales[i],
                      centerX: centerX,
                      centerY: centerY,
                      orbSize: nodeOrbSize,
                      progressRingSize: progressRingSize,
                      labelWidth: labelHalfW * 2,
                    ),
                ],
              ),
            ),
            if (hasEmptyFooter)
              SizedBox(
                height: footerReserve,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.isScanning
                          ? l10n.scanning
                          : l10n.dropFilesHint,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: widget.onEnterIp,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primaryOf(context),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                      ),
                      child: Text(
                        l10n.enterIp,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (overflowCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GlassContainer(
                  radius: 18,
                  blur: false,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  onTap: () => _showAllDevicesDialog(context, l10n),
                  child: Text(
                    l10n.moreDevices(overflowCount),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildOrbitNode({
    required DiscoveredDevice device,
    required double angleDeg,
    required double radius,
    required double centerX,
    required double centerY,
    required double orbSize,
    required double progressRingSize,
    required double labelWidth,
  }) {
    final rad = angleDeg * math.pi / 180.0;
    final nodeX = centerX + radius * math.cos(rad);
    final nodeY = centerY + radius * math.sin(rad);

    final active = widget.activeSendProgress;
    final isTransferTarget = active != null &&
        !active.isFinished &&
        active.direction == TransferDirection.send &&
        active.peer.fingerprint == device.info.fingerprint;

    final double? fraction;
    if (!isTransferTarget) {
      fraction = null;
    } else if (active.status == TransferStatus.waitingApproval) {
      fraction = 0.08;
    } else {
      fraction = active.fraction;
    }

    return Positioned(
      left: nodeX - labelWidth / 2,
      top: nodeY - progressRingSize / 2,
      width: labelWidth,
      child: _OrbitDeviceNode(
        device: device,
        orbSize: orbSize,
        progressRingSize: progressRingSize,
        progressFraction: fraction,
        isWaitingApproval: isTransferTarget &&
            active.status == TransferStatus.waitingApproval,
        onTap: () => widget.onTapDevice(device.info),
      ),
    );
  }

  Future<void> _showAllDevicesDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.tabSend),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 340),
          child: SizedBox(
            width: double.maxFinite,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.devices.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: AppColors.dividerOf(context),
              ),
              itemBuilder: (context, idx) {
                final item = widget.devices[idx];
                return ListTile(
                  leading: Icon(
                    _deviceIcon(item.info.deviceType),
                    color: AppColors.iconBlueOf(context),
                  ),
                  title: Text(item.info.alias),
                  subtitle: Text('${item.info.ip ?? "?"}:${item.info.port}'),
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    widget.onTapDevice(item.info);
                  },
                );
              },
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }

  static List<double> _anglesForCount(int count) {
    switch (count) {
      case 0:
        return const [];
      case 1:
        return const [-26];
      case 2:
        return const [195, -20];
      case 3:
        return const [202, -26, 36];
      case 4:
        return const [198, -24, 146, 34];
      case 5:
        return const [198, -24, 146, 34, -90];
      case 6:
        return const [198, -24, 146, 34, -135, -45];
      case 7:
        return const [198, -24, 146, 34, -142, -90, -38];
      default:
        return const [198, -24, 146, 34, -142, -90, -38, 118];
    }
  }

  static List<double> _radialScalesForCount(int count) {
    switch (count) {
      case 4:
        return const [1.0, 0.96, 1.0, 0.96];
      default:
        return List<double>.filled(count, 1.0);
    }
  }
}

class _ConcentricRing extends StatelessWidget {
  final double diameter;

  const _ConcentricRing({required this.diameter});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.ringFillOf(context),
        border: Border.all(color: AppColors.ringBorderOf(context), width: 0.75),
      ),
    );
  }
}

class _CenterSelfOrb extends StatelessWidget {
  final double size;
  final DeviceType deviceType;
  final bool isScanning;
  final String tooltip;
  final VoidCallback? onTap;

  const _CenterSelfOrb({
    required this.size,
    required this.deviceType,
    required this.isScanning,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final innerSize = size * 0.64;
    final isDark = AppColors.isDark(context);
    final iconBlue = AppColors.iconBlueOf(context);
    return Tooltip(
      message: tooltip,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.surfaceStrongOf(context),
          border: Border.all(color: AppColors.borderOf(context), width: 0.75),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowOf(context),
              blurRadius: 18,
              offset: const Offset(0, 6),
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
            onTap: onTap,
            customBorder: const CircleBorder(),
            splashColor: const Color(0x1F1F6FEB),
            child: Center(
              child: Container(
                width: innerSize,
                height: innerSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primarySoftOf(context),
                ),
                child: Center(
                  child: isScanning
                      ? SizedBox(
                          width: innerSize * 0.44,
                          height: innerSize * 0.44,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: iconBlue,
                          ),
                        )
                      : Icon(
                          _deviceIcon(deviceType),
                          size: innerSize * 0.48,
                          color: iconBlue,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbitQueuePill extends StatelessWidget {
  final SendQueueState queue;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _OrbitQueuePill({
    required this.queue,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label =
        '${l10n.itemsCount(queue.items.length)} · ${PathSanitizer.formatBytes(queue.totalBytes)}';

    return GlassContainer(
      radius: 17,
      blur: false,
      fill: AppColors.surfaceStrongOf(context),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_drive_file_outlined,
            size: 14,
            color: AppColors.iconBlueOf(context),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textOf(context),
                  ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onClear,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: AppColors.textMutedOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitDeviceNode extends StatelessWidget {
  final DiscoveredDevice device;
  final double orbSize;
  final double progressRingSize;
  final double? progressFraction;
  final bool isWaitingApproval;
  final VoidCallback onTap;

  const _OrbitDeviceNode({
    required this.device,
    required this.orbSize,
    required this.progressRingSize,
    required this.progressFraction,
    required this.isWaitingApproval,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final info = device.info;
    final isDark = AppColors.isDark(context);
    final tooltip =
        '${info.ip ?? "?"}:${info.port} · ${info.shortCode} · ${_sourceLabel(l10n, device.source)}';
    final percentText = progressFraction != null
        ? (isWaitingApproval ? '...' : '${(progressFraction! * 100).round()}%')
        : null;

    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          splashColor: const Color(0x1F1F6FEB),
          highlightColor: const Color(0x121F6FEB),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: progressRingSize,
                  height: progressRingSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (progressFraction != null)
                        IgnorePointer(
                          child: SizedBox.expand(
                            child: CustomPaint(
                              painter: _CircularProgressArcPainter(
                                fraction: progressFraction!,
                                arcColor: AppColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ),
                      Container(
                        width: orbSize,
                        height: orbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.surfaceStrongOf(context),
                          border: Border.all(
                            color: AppColors.borderOf(context),
                            width: 0.75,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.shadowOf(context),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                            if (!isDark)
                              const BoxShadow(
                                color: AppColors.shadowAmbient,
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            _deviceIcon(info.deviceType),
                            size: orbSize * 0.42,
                            color: AppColors.iconBlueOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  info.alias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textOf(context),
                  ),
                ),
                if (percentText != null)
                  Text(
                    percentText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.progressTextOf(context),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _sourceLabel(AppLocalizations l10n, DiscoverySource source) {
    switch (source) {
      case DiscoverySource.multicast:
        return l10n.sourceMulticast;
      case DiscoverySource.scan:
        return l10n.sourceScan;
      case DiscoverySource.manual:
        return l10n.sourceManual;
    }
  }
}

class _CircularProgressArcPainter extends CustomPainter {
  final double fraction;
  final Color arcColor;

  _CircularProgressArcPainter({
    required this.fraction,
    required this.arcColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 4.0) / 2;

    final trackPaint = Paint()
      ..color = arcColor.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.0;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0.02, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CircularProgressArcPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.arcColor != arcColor;
  }
}

class _OrbitScanPainter extends CustomPainter {
  final Animation<double> animation;
  final double minRadius;
  final double maxRadius;
  final Color waveColor;

  _OrbitScanPainter({
    required this.animation,
    required this.minRadius,
    required this.maxRadius,
    required this.waveColor,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final t = animation.value;

    for (var i = 0; i < 2; i++) {
      final raw = (t + i * 0.5) % 1.0;
      final eased = Curves.easeOut.transform(raw);
      final r = minRadius + (maxRadius - minRadius) * eased;
      final alpha = (1.0 - raw) * 0.28;
      if (alpha <= 0.005) continue;

      final paint = Paint()
        ..color = waveColor.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitScanPainter oldDelegate) {
    return oldDelegate.minRadius != minRadius ||
        oldDelegate.maxRadius != maxRadius ||
        oldDelegate.waveColor != waveColor;
  }
}

IconData _deviceIcon(DeviceType type) {
  switch (type) {
    case DeviceType.mobile:
      return Icons.smartphone_rounded;
    case DeviceType.desktop:
      return Icons.laptop_mac_rounded;
    case DeviceType.unknown:
      return Icons.devices_rounded;
  }
}
