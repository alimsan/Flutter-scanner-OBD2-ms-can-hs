import 'package:flutter/material.dart';

import '../core/bluetooth/obd_connection.dart';
import '../core/models/ecu_module.dart';
import '../state/obd_app_controller.dart';

/// Layar utama koneksi Bluetooth ELM327 dan pengaturan saklar fisik HS-CAN / MS-CAN.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onNavigateToScanner,
  });

  final ObdAppController controller;
  final VoidCallback onNavigateToScanner;

  Future<void> _handleBusChanged(
    BuildContext context,
    CanBusType targetBus,
  ) async {
    if (targetBus == controller.activeBus) return;

    if (targetBus == CanBusType.msCan) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pindahkan Saklar ke MS-CAN'),
          content: const Text(
            'Pastikan Anda sudah menggeser saklar fisik pada adapter ELM327 ke posisi MS-CAN (125 kbps) sebelum aplikasi mengirim perintah AT SP B.\n\n'
            'MS-CAN digunakan untuk membaca BCM (726), IPC/Speedometer (720), dan Audio (727).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Saklar Sudah di MS-CAN'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await controller.selectBus(targetBus);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (controller.lastError != null) ...[
          Card(
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: cs.onErrorContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      controller.lastError!,
                      style: TextStyle(color: cs.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      controller.isConnected
                          ? Icons.check_circle
                          : Icons.bluetooth_searching,
                      color: controller.isConnected
                          ? Colors.greenAccent
                          : cs.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.isConnected
                                ? (controller.connection.connectedDevice?.name ??
                                    'ELM327 Terhubung')
                                : 'Belum Terhubung ke Adapter',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            controller.isConnected
                                ? '${controller.connection.transportName} • ${controller.adapterVersion ?? 'ELM327 Ready'}'
                                : 'Gunakan Bluetooth Classic (SPP) atau Mode Simulasi untuk pengujian',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (controller.isBusy && controller.busyMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    controller.busyMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (controller.isConnected) ...[
                      FilledButton.icon(
                        onPressed: onNavigateToScanner,
                        icon: const Icon(Icons.car_repair),
                        label: const Text('Buka Scanner'),
                      ),
                      OutlinedButton.icon(
                        onPressed: controller.isBusy
                            ? null
                            : () => controller.reinitializeAdapter(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Re-Init AT Z'),
                      ),
                      OutlinedButton.icon(
                        onPressed: controller.isBusy
                            ? null
                            : controller.disconnect,
                        icon: const Icon(Icons.link_off),
                        label: const Text('Putuskan'),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: controller.isBusy
                            ? null
                            : controller.refreshPairedDevices,
                        icon: const Icon(Icons.bluetooth),
                        label: const Text('Cari Perangkat Paired'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: controller.isBusy
                            ? null
                            : controller.startSimulationMode,
                        icon: const Icon(Icons.science_outlined),
                        label: const Text('Mode Simulasi ELM327'),
                      ),
                    ],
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
                Text(
                  'Posisi Saklar & Jalur CAN',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'HS-CAN (500k) untuk mayoritas mobil 2015+ (Toyota/Daihatsu CAN & Ford/Mazda Engine, ABS 7B0/760). '
                  'MS-CAN (125k) untuk Ford/Mazda BCM/IPC. KWP2000 (AT SP 5) untuk unit transisi K-Line.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SegmentedButton<CanBusType>(
                  segments: const [
                    ButtonSegment<CanBusType>(
                      value: CanBusType.hsCan,
                      icon: Icon(Icons.speed),
                      label: Text('HS-CAN'),
                    ),
                    ButtonSegment<CanBusType>(
                      value: CanBusType.msCan,
                      icon: Icon(Icons.tune),
                      label: Text('MS-CAN'),
                    ),
                    ButtonSegment<CanBusType>(
                      value: CanBusType.kwpFast,
                      icon: Icon(Icons.cable),
                      label: Text('KWP2000'),
                    ),
                  ],
                  selected: {controller.activeBus},
                  onSelectionChanged: controller.isBusy
                      ? null
                      : (selection) =>
                          _handleBusChanged(context, selection.first),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('AT S0 (Spasi Hex Mati)'),
                  subtitle: const Text(
                    'Aktifkan untuk parsing cepat; matikan (AT S1) saat debugging manual di terminal.',
                  ),
                  value: controller.spacesOff,
                  onChanged: controller.isBusy
                      ? null
                      : (val) => controller.reinitializeAdapter(spacesOff: val),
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Perangkat Bluetooth Paired',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh perangkat paired',
                      onPressed: controller.isBusy
                          ? null
                          : controller.refreshPairedDevices,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (controller.pairedDevices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Belum ada perangkat dimuat. Pastikan adapter ELM327 sudah dipairing di Pengaturan Bluetooth Android (PIN 1234 atau 0000), lalu tekan "Cari Perangkat Paired".',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                else
                  ...controller.pairedDevices.map(
                    (ObdDevice device) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bluetooth),
                      title: Text(device.name),
                      subtitle: Text(device.address),
                      trailing: FilledButton(
                        onPressed: controller.isBusy
                            ? null
                            : () => controller.connectToDevice(device),
                        child: const Text('Hubungkan'),
                      ),
                    ),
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
                Text(
                  'Checklist Keamanan Field Testing',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('1. Putar kunci kontak ke IG-ON (Mesin MATI) atau parkir dengan rem tangan aktif.'),
                const SizedBox(height: 4),
                const Text('2. Pastikan saklar fisik ELM327 berada di HS-CAN sebelum scan Mesin / ABS.'),
                const SizedBox(height: 4),
                const Text('3. Jangan melakukan scan atau Clear DTC saat kendaraan sedang melaju.'),
                const SizedBox(height: 4),
                const Text('4. Gunakan chip ELM327 v1.5 (PIC18F25K80) agar perintah UDS/CAN stabil.'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
