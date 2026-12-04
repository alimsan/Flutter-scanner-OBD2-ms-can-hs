import 'package:flutter/material.dart';

import '../core/models/live_sensor.dart';
import '../state/obd_app_controller.dart';

/// Layar pemantauan sensor realtime (ECT, OIT/EOT, RPM, Aki, dan 4 Sensor Roda ABS).
class LiveDataScreen extends StatelessWidget {
  const LiveDataScreen({super.key, required this.controller});

  final ObdAppController controller;

  Future<void> _editSensorDialog(
    BuildContext context,
    LiveSensorSpec spec,
  ) async {
    final txCtrl = TextEditingController(text: spec.txHeader);
    final rxCtrl = TextEditingController(text: spec.rxHeader ?? '');
    final cmdsCtrl = TextEditingController(text: spec.commands.join(', '));

    final updated = await showDialog<LiveSensorSpec>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Atur PID ${spec.shortName}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: txCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'TX Header (misal 7E0, 760, atau AT)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: rxCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'RX Header (kosongkan jika tanpa filter)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: cmdsCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Daftar PID / DID (pisahkan koma)',
                  hintText: 'Contoh: 01 05, 22 F4 05',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final tx = txCtrl.text.trim().toUpperCase();
              final rx = rxCtrl.text.trim().toUpperCase();
              final cmds = cmdsCtrl.text
                  .split(',')
                  .map((e) => e.trim().toUpperCase())
                  .where((e) => e.isNotEmpty)
                  .toList();
              if (tx.isEmpty || cmds.isEmpty) return;

              Navigator.of(ctx).pop(
                spec.copyWith(
                  txHeader: tx,
                  rxHeader: rx.isEmpty ? null : rx,
                  clearRxHeader: rx.isEmpty,
                  commands: cmds,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    txCtrl.dispose();
    rxCtrl.dispose();
    cmdsCtrl.dispose();

    if (updated != null) {
      controller.updateLiveSpec(updated);
    }
  }

  double? _maxWheelSpeed(List<LiveSensorSpec> wheelSpecs) {
    double? maxSpeed;
    for (final spec in wheelSpecs) {
      final reading = controller.liveReadings[spec.id];
      final v = reading?.value;
      if (v != null && (maxSpeed == null || v > maxSpeed)) {
        maxSpeed = v;
      }
    }
    return maxSpeed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final filtered = controller.filteredLiveSpecs;
    final engineSpecs = filtered
        .where((s) => s.category == LiveSensorCategory.engine)
        .toList();
    final wheelSpecs = filtered
        .where((s) => s.category == LiveSensorCategory.wheels)
        .toList();
    final maxWheel = _maxWheelSpeed(wheelSpecs);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!controller.isConnected)
          Card(
            color: cs.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: cs.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Hubungkan adapter ELM327 atau aktifkan Mode Simulasi di tab Koneksi untuk membaca sensor realtime.',
                      style: TextStyle(color: cs.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      controller.isLivePolling
                          ? Icons.sensors
                          : Icons.speed_outlined,
                      color: controller.isLivePolling
                          ? Colors.greenAccent
                          : cs.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        controller.isLivePolling
                            ? 'Pemantauan Live Aktif (HS-CAN)'
                            : 'Pemantauan Sensor Realtime',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (controller.isLivePolling)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: cs.error,
                          foregroundColor: cs.onError,
                        ),
                        onPressed: controller.stopLivePolling,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('Stop Live'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: (!controller.isConnected || controller.isBusy)
                            ? null
                            : controller.startLivePolling,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Mulai Live'),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: (!controller.isConnected ||
                              controller.isBusy ||
                              controller.isLivePolling)
                          ? null
                          : controller.pollLiveOnce,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Baca 1x'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<LiveSensorFilter>(
                  segments: const [
                    ButtonSegment<LiveSensorFilter>(
                      value: LiveSensorFilter.all,
                      label: Text('Semua'),
                    ),
                    ButtonSegment<LiveSensorFilter>(
                      value: LiveSensorFilter.engine,
                      label: Text('Mesin'),
                    ),
                    ButtonSegment<LiveSensorFilter>(
                      value: LiveSensorFilter.wheels,
                      label: Text('4 Roda'),
                    ),
                  ],
                  selected: {controller.liveFilter},
                  onSelectionChanged: (selection) =>
                      controller.setLiveFilter(selection.first),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tip keselamatan: saat memantau sensor 4 roda sambil berjalan pelan, minta penumpang yang memegang HP atau uji per roda di dongkrak dengan aman.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        if (wheelSpecs.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            '4 Sensor Kecepatan Roda ABS (${wheelSpecs.first.txHeader})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: wheelSpecs.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.18,
            ),
            itemBuilder: (context, index) {
              final spec = wheelSpecs[index];
              final reading = controller.liveReadings[spec.id];
              final value = reading?.value;
              final hasAnomaly = maxWheel != null &&
                  maxWheel >= 5.0 &&
                  value != null &&
                  (maxWheel - value) >= 5.0;
              return _WheelSensorCard(
                spec: spec,
                reading: reading,
                hasAnomaly: hasAnomaly,
                onEdit: () => _editSensorDialog(context, spec),
              );
            },
          ),
        ],
        if (engineSpecs.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Sensor Mesin & Kelistrikan (ECT / OIT / RPM)',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...engineSpecs.map(
            (spec) => _EngineSensorCard(
              spec: spec,
              reading: controller.liveReadings[spec.id],
              onEdit: () => _editSensorDialog(context, spec),
            ),
          ),
        ],
      ],
    );
  }
}

class _WheelSensorCard extends StatelessWidget {
  const _WheelSensorCard({
    required this.spec,
    required this.reading,
    required this.hasAnomaly,
    required this.onEdit,
  });

  final LiveSensorSpec spec;
  final LiveSensorReading? reading;
  final bool hasAnomaly;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final unsupported = reading != null && !reading!.isSupported;
    final borderColor = hasAnomaly
        ? Colors.redAccent
        : (unsupported ? Colors.amber : cs.outlineVariant);

    return RepaintBoundary(
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor, width: hasAnomaly ? 1.8 : 1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      spec.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.tune, size: 16),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    reading?.formattedValue ?? '--',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: hasAnomaly ? Colors.redAccent : null,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(spec.unit, style: theme.textTheme.labelMedium),
                ],
              ),
              const Spacer(),
              if (hasAnomaly)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Anomali / Drop',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                )
              else
                Text(
                  reading == null
                      ? 'PID: ${spec.commands.first}'
                      : (reading!.isSupported
                          ? 'PID ${reading!.activeCommand}'
                          : (reading!.note ?? 'Tidak didukung')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: unsupported ? Colors.amber : cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EngineSensorCard extends StatelessWidget {
  const _EngineSensorCard({
    required this.spec,
    required this.reading,
    required this.onEdit,
  });

  final LiveSensorSpec spec;
  final LiveSensorReading? reading;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isWarn = reading?.isWarningHigh ?? false;
    final unsupported = reading != null && !reading!.isSupported;

    return RepaintBoundary(
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      reading == null
                          ? '${spec.txHeader} • PID: ${spec.commands.join(' / ')}'
                          : (reading!.isSupported
                              ? '${spec.txHeader} • ${reading!.activeCommand} • Hex: ${reading!.rawHex}'
                              : '${spec.txHeader} • ${reading!.note ?? 'Tidak didukung ECU'}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: unsupported ? Colors.amber : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        reading?.formattedValue ?? '--',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isWarn ? Colors.redAccent : null,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(spec.unit, style: theme.textTheme.labelMedium),
                    ],
                  ),
                  InkWell(
                    onTap: onEdit,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Ubah PID',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
