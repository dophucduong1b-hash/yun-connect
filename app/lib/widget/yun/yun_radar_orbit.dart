import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/util/favorites.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';

/// Concentric 4-ring orbital radar matching YunzyShare's Send screen (zero gradients):
/// - Center: white/navy orb containing local device icon (tap to rescan) + queue pill below (`N files · X MB`)
/// - Orbit: discovered LocalSend/YunConnect peers with live circular progress arc + percentage while sending.
class YunRadarOrbit extends StatefulWidget {
  final List<Device> devices;
  final List<FavoriteDevice> favoriteDevices;
  final Map<String, SendSessionState> sendSessions;
  final FileTransferNotifier fileTransferNotifier;
  final DeviceType selfDeviceType;
  final bool isScanning;
  final List<CrossFile> selectedFiles;
  final VoidCallback onRefresh;
  final ValueChanged<Device> onTapDevice;
  final ValueChanged<Device>? onLongPressDevice;
  final VoidCallback onTapQueue;
  final VoidCallback onClearQueue;
  final VoidCallback onEnterIp;

  const YunRadarOrbit({
    super.key,
    required this.devices,
    required this.favoriteDevices,
    required this.sendSessions,
    required this.fileTransferNotifier,
    required this.selfDeviceType,
    required this.isScanning,
    required this.selectedFiles,
    required this.onRefresh,
    required this.onTapDevice,
    this.onLongPressDevice,
    required this.onTapQueue,
    required this.onClearQueue,
    required this.onEnterIp,
  });

  @override
  State<YunRadarOrbit> createState() => _YunRadarOrbitState();
}

class _YunRadarOrbitState extends State<YunRadarOrbit> with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant YunRadarOrbit oldWidget) {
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

        final centerOrbSize = compact ? 78.0 : 96.0;
        final nodeOrbSize = compact ? 58.0 : 72.0;
        final progressRingSize = nodeOrbSize + (compact ? 14.0 : 16.0);
        final labelHalfW = compact ? 52.0 : 68.0;
        const labelHeight = 44.0;

        final maxRadarH = math.max(196.0, availH - footerReserve);
        final outerDiameter = math.min(availW * (compact ? 0.88 : 0.66), maxRadarH * 0.90).clamp(210.0, 410.0);
        final ring2 = outerDiameter * 0.78;
        final ring3 = outerDiameter * 0.55;
        final ring4 = outerDiameter * 0.34;

        final radarBoxH = hasEmptyFooter ? math.min(maxRadarH, outerDiameter + 18.0) : maxRadarH;

        final maxHorizR = math.max(66.0, availW / 2 - labelHalfW - 4);
        final maxVertR = math.max(66.0, radarBoxH / 2 - nodeOrbSize / 2 - labelHeight - 6);
        final orbitRadius = math.min(outerDiameter * 0.49, math.min(maxHorizR, maxVertR)).clamp(74.0, 198.0);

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
                              waveColor: YunColors.primaryOf(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: centerX - centerOrbSize / 2,
                    top: centerY - centerOrbSize / 2,
                    child: _CenterSelfOrb(
                      size: centerOrbSize,
                      deviceType: widget.selfDeviceType,
                      isScanning: widget.isScanning,
                      tooltip: t.sendTab.scan,
                      onTap: widget.onRefresh,
                    ),
                  ),
                  if (widget.selectedFiles.isNotEmpty)
                    Positioned(
                      left: centerX - 115,
                      top: centerY + centerOrbSize / 2 + 12,
                      width: 230,
                      child: Center(
                        child: _OrbitQueuePill(
                          selectedFiles: widget.selectedFiles,
                          onTap: widget.onTapQueue,
                          onClear: widget.onClearQueue,
                        ),
                      ),
                    ),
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
                      widget.isScanning ? t.sendTab.scan : t.sendTab.nearbyDevices,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: YunColors.textMutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    YunSurface(
                      radius: 20,
                      fill: YunColors.surfaceStrongOf(context),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      onTap: widget.onEnterIp,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lan_outlined,
                            size: 16,
                            color: YunColors.primaryOf(context),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            t.sendTab.manualSending,
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: YunColors.primaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else if (overflowCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: YunSurface(
                  radius: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  onTap: () => _showAllDevicesDialog(context),
                  child: Text(
                    '+$overflowCount ${t.sendTab.nearbyDevices}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: YunColors.primaryOf(context),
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
    required Device device,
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

    final favoriteEntry = widget.favoriteDevices.findDevice(device);
    final displayAlias = favoriteEntry?.alias ?? device.alias;

    // Locate most relevant active send session targeting this peer.
    SendSessionState? matchedSession;
    for (final s in widget.sendSessions.values) {
      if (s.target.fingerprint == device.fingerprint || (s.target.ip != null && s.target.ip == device.ip)) {
        matchedSession = s;
        break;
      }
    }

    double? fraction;
    bool isWaiting = false;
    if (matchedSession != null) {
      if (matchedSession.status == SessionStatus.waiting) {
        fraction = 0.08;
        isWaiting = true;
      } else if (matchedSession.status == SessionStatus.sending) {
        final totalBytes = matchedSession.files.values.fold<int>(0, (sum, f) => sum + math.max(1, f.file.size));
        double weighted = 0;
        for (final entry in matchedSession.files.entries) {
          final fileProgress = widget.fileTransferNotifier.getProgress(
            sessionId: matchedSession.sessionId,
            fileId: entry.key,
          );
          weighted += fileProgress * math.max(1, entry.value.file.size);
        }
        fraction = totalBytes > 0 ? (weighted / totalBytes).clamp(0.02, 1.0) : 0.05;
      }
    }

    return Positioned(
      left: nodeX - labelWidth / 2,
      top: nodeY - progressRingSize / 2,
      width: labelWidth,
      child: _OrbitDeviceNode(
        device: device,
        displayAlias: displayAlias,
        isFavorite: favoriteEntry != null,
        orbSize: orbSize,
        progressRingSize: progressRingSize,
        progressFraction: fraction,
        isWaitingApproval: isWaiting,
        onTap: () => widget.onTapDevice(device),
        onLongPress: widget.onLongPressDevice != null ? () => widget.onLongPressDevice!(device) : null,
      ),
    );
  }

  Future<void> _showAllDevicesDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.sendTab.nearbyDevices),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400, maxHeight: 340),
          child: SizedBox(
            width: double.maxFinite,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.devices.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: YunColors.dividerOf(context),
              ),
              itemBuilder: (context, idx) {
                final item = widget.devices[idx];
                final fav = widget.favoriteDevices.findDevice(item);
                return ListTile(
                  leading: Icon(
                    yunDeviceIcon(item.deviceType),
                    color: YunColors.iconBlueOf(context),
                  ),
                  title: Text(fav?.alias ?? item.alias),
                  subtitle: Text('${item.ip ?? "?"}:${item.port}'),
                  trailing: fav != null ? Icon(Icons.favorite_rounded, size: 16, color: YunColors.primaryOf(context)) : null,
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    widget.onTapDevice(item);
                  },
                );
              },
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(t.general.close),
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
    if (count == 4) {
      return const [1.0, 0.96, 1.0, 0.96];
    }
    return List<double>.filled(count, 1.0);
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
        color: YunColors.ringFillOf(context),
        border: Border.all(color: YunColors.ringBorderOf(context), width: 1.0),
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
    final isDark = YunColors.isDark(context);
    final iconBlue = YunColors.iconBlueOf(context);
    return Tooltip(
      message: tooltip,
      child: Container(
        width: size,
        height: size,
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
            onTap: onTap,
            customBorder: const CircleBorder(),
            splashColor: const Color(0x1F1F6FEB),
            child: Center(
              child: Container(
                width: innerSize,
                height: innerSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: YunColors.primarySoftOf(context),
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
                          yunDeviceIcon(deviceType),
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
  final List<CrossFile> selectedFiles;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _OrbitQueuePill({
    required this.selectedFiles,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final totalBytes = selectedFiles.fold<int>(0, (sum, file) => sum + file.size);
    final label = '${t.sendTab.selection.files(files: selectedFiles.length)} · ${totalBytes.asReadableFileSize}';

    return YunSurface(
      radius: 17,
      fill: YunColors.surfaceStrongOf(context),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_drive_file_outlined,
            size: 14,
            color: YunColors.iconBlueOf(context),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: YunColors.textOf(context),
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
                color: YunColors.textMutedOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitDeviceNode extends StatelessWidget {
  final Device device;
  final String displayAlias;
  final bool isFavorite;
  final double orbSize;
  final double progressRingSize;
  final double? progressFraction;
  final bool isWaitingApproval;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _OrbitDeviceNode({
    required this.device,
    required this.displayAlias,
    required this.isFavorite,
    required this.orbSize,
    required this.progressRingSize,
    required this.progressFraction,
    required this.isWaitingApproval,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = YunColors.isDark(context);
    final tooltip = '${device.ip ?? "WebRTC"}:${device.port} · ${device.deviceModel ?? device.deviceType.name}';
    final percentText = progressFraction != null ? (isWaitingApproval ? '...' : '${(progressFraction! * 100).round()}%') : null;

    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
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
                                arcColor: YunColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ),
                      Container(
                        width: orbSize,
                        height: orbSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: YunColors.surfaceStrongOf(context),
                          border: Border.all(
                            color: YunColors.borderOf(context),
                            width: 1.0,
                          ),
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
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Icon(
                              yunDeviceIcon(device.deviceType),
                              size: orbSize * 0.42,
                              color: YunColors.iconBlueOf(context),
                            ),
                            if (isFavorite)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: YunColors.primarySoftOf(context),
                                  ),
                                  child: Icon(
                                    Icons.star_rounded,
                                    size: 10,
                                    color: YunColors.primaryOf(context),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  displayAlias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: YunColors.textOf(context),
                  ),
                ),
                if (percentText != null)
                  Text(
                    percentText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: YunColors.progressTextOf(context),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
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
    return oldDelegate.fraction != fraction || oldDelegate.arcColor != arcColor;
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
    return oldDelegate.minRadius != minRadius || oldDelegate.maxRadius != maxRadius || oldDelegate.waveColor != waveColor;
  }
}

IconData yunDeviceIcon(DeviceType type) {
  switch (type) {
    case DeviceType.mobile:
      return Icons.smartphone_rounded;
    case DeviceType.desktop:
      return Icons.laptop_mac_rounded;
    case DeviceType.web:
      return Icons.language_rounded;
    case DeviceType.headless:
      return Icons.terminal_rounded;
    case DeviceType.server:
      return Icons.dns_rounded;
  }
}
