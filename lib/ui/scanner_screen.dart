import 'package:flutter/material.dart';

import '../core/models/dtc_result.dart';
import '../core/models/ecu_module.dart';
import '../core/protocol/elm327_controller.dart';
import '../state/obd_app_controller.dart';

/// Layar pemindaian DTC Engine (OBD-II) dan ABS/U3000/BCM (UDS ISO 14229).
class ScannerScreen extends StatelessWidget {
  const ScannerScreen({super.key, required this.controller});

  final ObdAppController controller;

  Future<void> _confirmClearDtc(BuildContext context, EcuModule module) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus DTC ${module.shortName}?'),
        content: Text(
          'Aplikasi akan mengirim perintah hapus DTC '
          '(${module.protocol == DiagnosticProtocol.obd2 ? 'Mode 04' : 'UDS 14 FF FF FF'}) '
          'ke modul ${module.name} (${module.txHeader}).\n\n'
          'Pastikan mobil berhenti/parkir dan masalah utama sudah dicatat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus DTC'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearModuleDtcs(module);
    }
  }

  Future<void> _showModuleEditor(
    BuildContext context, {
    EcuModule? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final shortCtrl = TextEditingController(text: existing?.shortName ?? '');
    final txCtrl = TextEditingController(text: existing?.txHeader ?? '760');
    final rxCtrl = TextEditingController(text: existing?.rxHeader ?? '768');
    var bus = existing?.busType ?? controller.activeBus;
    var protocol = existing?.protocol ?? DiagnosticProtocol.uds;
    var useRxFilter = existing?.useRxFilter ?? true;

    final saved = await showDialog<EcuModule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Modul Custom' : 'Edit ${existing.shortName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Modul'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: shortCtrl,
                  decoration: const InputDecoration(labelText: 'Label Singkat'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: txCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'TX Header (AT SH)',
                    hintText: 'Contoh: 760 atau 7B0',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: rxCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'RX Header (AT CRA)',
                    hintText: 'Contoh: 768 atau 7B8',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<CanBusType>(
                  initialValue: bus,
                  decoration: const InputDecoration(labelText: 'Jalur CAN'),
                  items: CanBusType.values
                      .map(
                        (b) => DropdownMenuItem(value: b, child: Text(b.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocalState(() => bus = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<DiagnosticProtocol>(
                  initialValue: protocol,
                  decoration: const InputDecoration(labelText: 'Protokol'),
                  items: DiagnosticProtocol.values
                      .map(
                        (p) => DropdownMenuItem(value: p, child: Text(p.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocalState(() => protocol = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Gunakan Filter AT CRA'),
                  subtitle: const Text(
                    'Matikan jika modul merespons NO DATA dengan filter RX aktif.',
                  ),
                  value: useRxFilter,
                  onChanged: (v) => setLocalState(() => useRxFilter = v),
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
                if (tx.isEmpty) return;
                final rx = rxCtrl.text.trim().toUpperCase();
                final name = nameCtrl.text.trim().isEmpty
                    ? 'Modul $tx'
                    : nameCtrl.text.trim();
                final shortName = shortCtrl.text.trim().isEmpty
                    ? tx
                    : shortCtrl.text.trim();
                Navigator.of(ctx).pop(
                  EcuModule(
                    id: existing?.id ??
                        'custom_${DateTime.now().millisecondsSinceEpoch}',
                    name: name,
                    shortName: shortName,
                    txHeader: tx,
                    rxHeader: rx.isEmpty ? null : rx,
                    useRxFilter: useRxFilter,
                    busType: bus,
                    protocol: protocol,
                    brandPreset: controller.selectedBrand,
                    isCustom: existing?.isCustom ?? true,
                  ),
                );
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    shortCtrl.dispose();
    txCtrl.dispose();
    rxCtrl.dispose();

    if (saved != null) {
      controller.upsertModule(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final activeModules = controller.modulesForActiveBus;
    final dtcs = controller.allDtcs;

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
                      'Hubungkan adapter Bluetooth atau aktifkan Mode Simulasi di tab Koneksi terlebih dahulu.',
                      style: TextStyle(color: cs.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aksi Cepat (${controller.activeBus.label})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (controller.isBusy && controller.busyMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    controller.busyMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: (!controller.isConnected || controller.isBusy)
                          ? null
                          : controller.scanEngineQuick,
                      icon: const Icon(Icons.engineering),
                      label: const Text('Scan Engine'),
                    ),
                    FilledButton.icon(
                      onPressed: (!controller.isConnected || controller.isBusy)
                          ? null
                          : controller.scanAbsQuick,
                      icon: const Icon(Icons.tire_repair),
                      label: const Text('Scan ABS / U3000'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: (!controller.isConnected || controller.isBusy)
                          ? null
                          : controller.scanAllForActiveBus,
                      icon: const Icon(Icons.radar),
                      label: Text('Scan Semua ${controller.activeBus.label}'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<VehicleBrandPreset>(
                        isExpanded: true,
                        initialValue: controller.selectedBrand,
                        decoration: const InputDecoration(
                          labelText: 'Preset CAN ID Merek Mobil',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: VehicleBrandPreset.values
                            .map(
                              (preset) => DropdownMenuItem(
                                value: preset,
                                child: Text(
                                  preset.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: controller.isBusy
                            ? null
                            : (preset) {
                                if (preset != null) {
                                  controller.setBrandPreset(preset);
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Tambah Modul Custom',
                      onPressed: () => _showModuleEditor(context),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Daftar Modul di ${controller.activeBus.label}',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                ...activeModules.map((module) {
                  final outcome = controller.scanOutcomes[module.id];
                  return _ModuleTile(
                    module: module,
                    outcome: outcome,
                    enabled: controller.isConnected && !controller.isBusy,
                    onScan: () => controller.scanModule(module),
                    onEdit: () => _showModuleEditor(context, existing: module),
                    onClear: () => _confirmClearDtc(context, module),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Hasil Pembacaan DTC (${dtcs.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (dtcs.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                controller.scanOutcomes.isEmpty
                    ? 'Belum ada hasil scan. Tekan "Scan Engine", "Scan ABS / U3000", atau "Scan Semua".'
                    : 'Tidak ada kode error (DTC) yang ditemukan pada modul yang berhasil dipindai.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          )
        else
          ...dtcs.map((dtc) => _DtcCard(dtc: dtc)),
        ...controller.scanOutcomes.values
            .where((o) => !o.succeeded && o.diagnosticNote != null)
            .map(
              (o) => Card(
                color: cs.surfaceContainerHighest,
                child: ListTile(
                  leading: const Icon(Icons.warning_amber, color: Colors.amber),
                  title: Text('${o.module.name} (${o.module.txHeader})'),
                  subtitle: Text(o.diagnosticNote!),
                ),
              ),
            ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.module,
    required this.outcome,
    required this.enabled,
    required this.onScan,
    required this.onEdit,
    required this.onClear,
  });

  final EcuModule module;
  final ModuleScanOutcome? outcome;
  final bool enabled;
  final VoidCallback onScan;
  final VoidCallback onEdit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final badgeText = outcome == null
        ? 'Belum dipindai'
        : (outcome!.succeeded
            ? (outcome!.dtcs.isEmpty
                ? 'Bersih (0 DTC)'
                : '${outcome!.dtcs.length} DTC')
            : (outcome!.negativeResponseCode != null
                ? 'NRC 0x${outcome!.negativeResponseCode}'
                : 'NO DATA'));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  module.name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeText,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'TX: ${module.txHeader}'
            '${module.useRxFilter && module.rxHeader != null ? ' • RX: ${module.rxHeader}' : ' • Tanpa Filter RX'}'
            ' • ${module.protocol.label}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Edit CAN Header',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Clear DTC modul ini',
                onPressed: enabled ? onClear : null,
                icon: const Icon(Icons.delete_sweep_outlined, size: 20),
              ),
              const SizedBox(width: 4),
              FilledButton.tonal(
                onPressed: enabled ? onScan : null,
                child: const Text('Scan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DtcCard extends StatelessWidget {
  const _DtcCard({required this.dtc});

  final DtcResult dtc;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUrgent = dtc.isActive || dtc.code == 'U3000';
    final badgeColor = isUrgent ? Colors.redAccent : Colors.amber;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: badgeColor),
                  ),
                  child: Text(
                    dtc.displayCode,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      color: badgeColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${dtc.moduleName}${dtc.sourceCanId != null ? ' (${dtc.sourceCanId})' : ''}',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              dtc.description,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (dtc.ftbDescription != null) ...[
              const SizedBox(height: 4),
              Text(
                'Sub-kode FTB (${dtc.ftb}): ${dtc.ftbDescription}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (dtc.statusFlags != null)
                  ...dtc.statusFlags!.labels.map(
                    (label) => Chip(
                      label: Text(label),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                else if (dtc.obdStatusLabel != null)
                  Chip(
                    label: Text(dtc.obdStatusLabel!),
                    visualDensity: VisualDensity.compact,
                  ),
                Chip(
                  label: Text('Hex: ${dtc.rawHex}'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
