import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_settings.dart';
import '../boatmanager.dart';
import '../feed_def.dart';
import '../forwarder_service.dart';
import '../labels.dart';
import '../l10n_ext.dart';
import '../message_stats.dart';
import '../reception_page.dart';
import '../send_page.dart';
import '../target_config.dart';
import '../themes.dart';
import 'mini_common.dart';
import 'mini_runtime.dart';

class ReceptionLens extends StatefulWidget {
  final MiniRuntime runtime;

  const ReceptionLens({super.key, required this.runtime});

  @override
  State<ReceptionLens> createState() => _ReceptionLensState();
}

class _ReceptionLensState extends State<ReceptionLens> {
  Future<void> _toggleReception(
    ReceptionPageState reception,
    bool running,
  ) async {
    if (running) {
      await reception.stopReception();
    } else {
      await reception.startReception();
    }
  }

  Future<void> _toggleFeed(
    ReceptionPageState reception,
    FeedDef feed,
    bool value,
  ) async {
    await reception.toggleFeed(feed, value);
    if (mounted) setState(() {});
  }

  Future<void> _toggleSimulation(
    ReceptionPageState reception,
    bool value,
  ) async {
    await reception.toggleSimFeed(value);
    if (mounted) setState(() {});
  }

  Color _dotColor(BuildContext context, FeedDotColor color) {
    final scheme = Theme.of(context).colorScheme;
    final appColors =
        Theme.of(context).extension<AppColors>() ?? AppColors.dark;
    return switch (color) {
      FeedDotColor.green => appColors.success,
      FeedDotColor.red => appColors.danger,
      FeedDotColor.orange => appColors.warning,
      FeedDotColor.grey => scheme.outline,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reception = widget.runtime.reception();
    if (reception == null) return MiniMessage(l10n.miniNoFrame);
    final rate = context.select<MessageStats, double>(
      (s) => s.messagesPerSecond,
    );

    return ValueListenableBuilder<bool>(
      valueListenable: widget.runtime.receptionRunning,
      builder: (context, running, _) {
        return ListenableBuilder(
          listenable: reception.sim,
          builder: (context, _) {
            final feeds = reception.allFeeds;
            final now = DateTime.now();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MiniHeader(
                  title: l10n.tabReception,
                  trailing: MiniActionButton(
                    label: running ? l10n.receptionStop : l10n.receptionStart,
                    icon: running ? Icons.stop : Icons.play_arrow,
                    emphasis: !running,
                    onPressed: () => _toggleReception(reception, running),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: Row(
                    children: [
                      Icon(
                        running ? Icons.sensors : Icons.sensors_off,
                        size: 13,
                        color: running
                            ? (Theme.of(context).extension<AppColors>() ??
                                      AppColors.dark)
                                  .success
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          running ? l10n.miniSources : l10n.miniForwardingOff,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      if (running)
                        Text(
                          l10n.statsPerSecond(rate.toStringAsFixed(0)),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                ),
                const MiniDivider(),
                Expanded(
                  child: ValueListenableBuilder<Map<String, FeedStatus>>(
                    valueListenable: reception.forwarderService.feedStatuses,
                    builder: (context, statuses, _) {
                      return ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: feeds.length + 1,
                        itemBuilder: (context, index) {
                          final isSim = index == 0;
                          if (isSim) {
                            final enabled =
                                reception.feedEnabled[kSimulationFeedKey] ??
                                false;
                            final status =
                                enabled && running && reception.sim.isRunning
                                ? FeedStatus(
                                    connected: true,
                                    lastMessageAt: now,
                                    messageCount:
                                        reception.sim.config.boatCount,
                                  )
                                : const FeedStatus();
                            return _FeedRow(
                              name: l10n.tabSimulation,
                              icon: Icons.science_outlined,
                              enabled: enabled,
                              status: status,
                              running: running,
                              dotColor: _dotColor(
                                context,
                                feedDotColor(status, now),
                              ),
                              onChanged: (v) => _toggleSimulation(reception, v),
                            );
                          }
                          final feed = feeds[index - 1];
                          final enabled =
                              reception.feedEnabled[feed.key] ?? false;
                          final status = running && enabled
                              ? statuses[feed.displayName]
                              : null;
                          return _FeedRow(
                            name: feed.displayName,
                            icon: _feedIcon(feed.type),
                            enabled: enabled,
                            status: status,
                            running: running,
                            dotColor: _dotColor(
                              context,
                              feedDotColor(status, now),
                            ),
                            onChanged: (v) => _toggleFeed(reception, feed, v),
                          );
                        },
                      );
                    },
                  ),
                ),
                const MiniDivider(),
                ValueListenableBuilder<String?>(
                  valueListenable: reception.latestMessage,
                  builder: (context, message, _) {
                    final line = message?.trim() ?? '';
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(10, 3, 4, 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              line.isEmpty ? l10n.miniNoFrame : line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                          MiniIconButton(
                            icon: Icons.copy_rounded,
                            tooltip: l10n.tooltipCopy,
                            size: 14,
                            onPressed: line.isEmpty
                                ? null
                                : () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: line),
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(l10n.copied),
                                        duration: const Duration(seconds: 1),
                                      ),
                                    );
                                  },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  IconData _feedIcon(FeedType type) => switch (type) {
    FeedType.network => Icons.lan_outlined,
    FeedType.file => Icons.insert_drive_file_outlined,
    FeedType.serial => Icons.usb,
    FeedType.rtlsdr => Icons.radio_outlined,
  };
}

class _FeedRow extends StatelessWidget {
  final String name;
  final IconData icon;
  final bool enabled;
  final bool running;
  final FeedStatus? status;
  final Color dotColor;
  final ValueChanged<bool> onChanged;

  const _FeedRow({
    required this.name,
    required this.icon,
    required this.enabled,
    required this.running,
    required this.status,
    required this.dotColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!enabled),
      child: SizedBox(
        height: 28,
        child: Padding(
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Icon(icon, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: enabled ? FontWeight.w600 : FontWeight.w400,
                    color: enabled ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (running && (status?.messageCount ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    '${status!.messageCount}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              SizedBox(
                width: 34,
                height: 22,
                child: FittedBox(
                  child: Switch(
                    value: enabled,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: onChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SendLens extends StatelessWidget {
  final MiniRuntime runtime;

  const SendLens({super.key, required this.runtime});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final targets = context.watch<AppSettings>().targets;
    return ValueListenableBuilder<bool>(
      valueListenable: runtime.receptionRunning,
      builder: (context, running, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MiniHeader(
              title: l10n.tabSend,
              trailing: MiniIconButton(
                key: const ValueKey('mini-send-add'),
                icon: Icons.add,
                tooltip: l10n.sendAddDestination,
                onPressed: running ? null : runtime.onAddDestination,
              ),
            ),
            if (running)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l10n.sendLockedBanner,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (targets.isEmpty)
              Expanded(
                child: MiniMessage(l10n.miniNoDestinations, icon: Icons.outbox),
              )
            else
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: targets.length,
                  itemBuilder: (context, index) {
                    final target = targets[index];
                    final edit = runtime.onEditDestination;
                    return _TargetRow(
                      target: target,
                      locked: running,
                      onChanged: (v) {
                        if (running) return;
                        runtime.send()?.toggleTarget(
                          target.copyWith(enabled: v),
                        );
                      },
                      onEdit: running || edit == null
                          ? null
                          : () => edit(target),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TargetRow extends StatelessWidget {
  final TargetConfig target;
  final bool locked;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onEdit;

  const _TargetRow({
    required this.target,
    required this.locked,
    required this.onChanged,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final href = targetEndpointLabel(context, target);
    final protocol = protocolLabelLocalized(target.protocol, context.l10n);
    return InkWell(
      onTap: locked ? null : () => onChanged(!target.enabled),
      child: SizedBox(
        height: 36,
        child: Padding(
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(
                  color: target.enabled ? scheme.primary : scheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      target.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: target.enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '$protocol · $href',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (onEdit != null)
                MiniIconButton(
                  key: ValueKey('mini-send-edit-${target.id}'),
                  icon: Icons.edit_outlined,
                  tooltip: context.l10n.tooltipSendEdit,
                  size: 14,
                  onPressed: onEdit,
                ),
              Opacity(
                opacity: locked ? 0.45 : 1,
                child: SizedBox(
                  width: 34,
                  height: 22,
                  child: FittedBox(
                    child: Switch(
                      value: target.enabled,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: locked ? null : onChanged,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatsLens extends StatelessWidget {
  const StatsLens({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stats = context.watch<MessageStats>();
    context.select<BoatManager, int>((b) => b.boatsVersion);
    final vessels = context.read<BoatManager>().boats.length;
    final scheme = Theme.of(context).colorScheme;
    final history = stats.rateHistory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniHeader(title: l10n.tabStats),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: l10n.statsReceived,
                  value: '${stats.totalReceived}',
                  color: scheme.primary,
                ),
              ),
              Expanded(
                child: _StatTile(
                  label: l10n.statsDecoded,
                  value: '${stats.totalDecoded}',
                  color: scheme.tertiary,
                ),
              ),
              Expanded(
                child: _StatTile(
                  label: l10n.statsPerSecondLabel,
                  value: stats.messagesPerSecond.toStringAsFixed(0),
                  color: scheme.secondary,
                ),
              ),
              Expanded(
                child: _StatTile(
                  label: l10n.miniVessels,
                  value: '$vessels',
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: history,
                  color: scheme.primary,
                  grid: scheme.outlineVariant,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final Color grid;

  _SparklinePainter({
    required this.values,
    required this.color,
    required this.grid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (values.length < 2) return;
    var maxValue = 0.0;
    for (final value in values) {
      if (value > maxValue) maxValue = value;
    }
    if (maxValue <= 0) maxValue = 1;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y =
          size.height - (values[i] / maxValue).clamp(0.0, 1.0) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.values.length != values.length;
}

class SimulationLens extends StatelessWidget {
  final MiniRuntime runtime;

  const SimulationLens({super.key, required this.runtime});

  Future<void> _startReception(ReceptionPageState reception) =>
      reception.startReception();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reception = runtime.reception();
    if (reception == null) return MiniMessage(l10n.simInfoBanner);
    return ValueListenableBuilder<bool>(
      valueListenable: runtime.receptionRunning,
      builder: (context, running, _) {
        return ListenableBuilder(
          listenable: reception.sim,
          builder: (context, _) {
            final sim = reception.sim;
            final enabled = reception.feedEnabled[kSimulationFeedKey] ?? false;
            final active = running && enabled && sim.isRunning;
            final scheme = Theme.of(context).colorScheme;
            final appColors =
                Theme.of(context).extension<AppColors>() ?? AppColors.dark;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MiniHeader(title: l10n.tabSimulation),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? appColors.success : scheme.outline,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          active ? l10n.tabSimulation : l10n.receptionStop,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      MiniActionButton(
                        label: !running
                            ? l10n.receptionStart
                            : active
                            ? l10n.miniSimulationStop
                            : l10n.miniSimulationStart,
                        icon: running && active ? Icons.stop : Icons.play_arrow,
                        emphasis: !active,
                        onPressed: () async {
                          if (!running) {
                            await _startReception(reception);
                            return;
                          }
                          await reception.toggleSimFeed(!active);
                        },
                      ),
                    ],
                  ),
                ),
                if (active)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: Text(
                      '${l10n.simVessels}: ${sim.config.boatCount} · '
                      '${l10n.simIntervalS}: ${sim.config.emitIntervalSec}s',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                if (!running)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                    child: Text(
                      l10n.simInfoBanner,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: MiniActionButton(
                    label: l10n.miniOpenFull,
                    icon: Icons.open_in_full,
                    onPressed: () => runtime.onSelectTab(6),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
