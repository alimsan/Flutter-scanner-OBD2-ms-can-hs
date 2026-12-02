import 'dart:async';

import 'package:flutter/material.dart';

import '../core/protocol/elm327_controller.dart';
import '../state/obd_app_controller.dart';

/// Definisi satu langkah pada wizard Throttle Body & Idle Relearn.
class _RelearnStep {
  const _RelearnStep({
    required this.id,
    required this.title,
    required this.instruction,
    this.durationSeconds = 0,
    this.safetyWarning,
    this.requiresPrepChecklist = false,
    this.hasPcmResetButton = false,
    this.requiresWarmupTarget = false,
  });

  final String id;
  final String title;
  final String instruction;
  final int durationSeconds;
  final String? safetyWarning;
  final bool requiresPrepChecklist;
  final bool hasPcmResetButton;
  final bool requiresWarmupTarget;
}

/// Layar Service ramah pengguna awam untuk Throttle Body & Idle Air Relearn
/// (Ford Fiesta, Mazda 2, EcoSport, Focus, dan mobil bensin drive-by-wire).
class ServiceScreen extends StatefulWidget {
  const ServiceScreen({super.key, required this.controller});

  final ObdAppController controller;

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  bool _isAutomaticTransmission = true;
  int _currentStepIndex = 0;

  // Checklist wajib di Langkah 1.
  bool _chkParked = false;
  bool _chkLoadsOff = false;
  bool _chkIgnitionOn = false;

  // Countdown timer untuk langkah yang sedang aktif.
  Timer? _timer;
  int _remainingSeconds = 0;
  bool _timerRunning = false;
  bool _timerCompleted = false;

  List<_RelearnStep> get _steps {
    return [
      const _RelearnStep(
        id: 'prep',
        title: '1. Persiapan Aman',
        instruction:
            'Sebelum mulai kalibrasi ulang throttle body, pastikan kondisi mobil sudah aman dan semua beban listrik mati agar PCM bisa belajar posisi idle murni.',
        requiresPrepChecklist: true,
      ),
      const _RelearnStep(
        id: 'reset',
        title: '2. Reset PCM & Baca Posisi Throttle',
        instruction:
            'Posisi kunci masih IG-ON (Mesin MATI), jangan sentuh pedal gas sama sekali. Tekan "Jalankan Reset PCM (7E0)" lalu mulai timer 30 detik agar katup throttle mencari ulang titik buka-tutupnya.',
        durationSeconds: 30,
        hasPcmResetButton: true,
      ),
      const _RelearnStep(
        id: 'ig_off',
        title: '3. Matikan Kunci Kontak (IG-OFF)',
        instruction:
            'Putar kunci kontak ke posisi OFF total (cabut kunci/matikan tombol Start-Stop), lalu tunggu selama 15 detik agar PCM menyimpan posisi dasar throttle.',
        durationSeconds: 15,
      ),
      const _RelearnStep(
        id: 'warmup',
        title: '4. Nyalakan Mesin Tanpa Gas (Panaskan)',
        instruction:
            'Nyalakan mesin TANPA menginjak pedal gas. Biarkan AC, audio, dan lampu tetap MATI. Pantau indikator suhu ECT di atas sampai mencapai minimal 80°C (suhu kerja normal).',
        requiresWarmupTarget: true,
      ),
      const _RelearnStep(
        id: 'idle_no_load',
        title: '5. Idle Tanpa Beban (AC OFF)',
        instruction:
            'Pastikan transmisi di P (Matik) atau Netral (Manual) dan AC masih MATI. Jangan sentuh pedal gas selama 90 detik agar PCM merekam idle dasar.',
        durationSeconds: 90,
      ),
      const _RelearnStep(
        id: 'idle_ac',
        title: '6. Idle Beban Penuh (AC ON)',
        instruction:
            'Nyalakan AC (blower sedang/dingin) sementara transmisi tetap di P / Netral. Jangan sentuh gas dan jalankan timer 90 detik agar PCM merekam kompensasi beban AC.',
        durationSeconds: 90,
      ),
      if (_isAutomaticTransmission)
        const _RelearnStep(
          id: 'idle_drive',
          title: '7. Idle Posisi D + AC ON (Matik)',
          instruction:
              'Injak pedal rem dengan kuat (rem tangan tetap aktif), geser tuas ke D sementara AC masih ON, lalu tahan selama 60 detik. Setelah selesai, kembalikan ke P.',
          durationSeconds: 60,
          safetyWarning:
              'WAJIB: Rem tangan ditarik penuh, kaki kanan tetap menginjak rem, dan pastikan area depan mobil kosong!',
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _syncTimerForStep(0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimerForStep(int index) {
    _timer?.cancel();
    final steps = _steps;
    final clamped = index.clamp(0, steps.length - 1);
    _currentStepIndex = clamped;
    _remainingSeconds = steps[clamped].durationSeconds;
    _timerRunning = false;
    _timerCompleted = false;
  }

  void _goToStep(int index) {
    setState(() {
      _syncTimerForStep(index);
    });
  }

  void _startTimer() {
    if (_remainingSeconds <= 0 || _timerRunning) return;
    _timer?.cancel();
    setState(() {
      _timerRunning = true;
      _timerCompleted = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _timerRunning = false;
          _timerCompleted = true;
        });
      } else {
        setState(() {
          _remainingSeconds -= 1;
        });
      }
    });
  }

  void _pauseTimer() {
    _timer?.cancel();
    setState(() {
      _timerRunning = false;
    });
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = _steps[_currentStepIndex].durationSeconds;
      _timerRunning = false;
      _timerCompleted = false;
    });
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _confirmAndRunPcmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jalankan Reset PCM (7E0)?'),
        content: const Text(
          'Pastikan:\n'
          '• Mobil berhenti total & rem tangan aktif.\n'
          '• Kunci kontak IG-ON dengan MESIN MATI.\n'
          '• Kaki tidak menginjak pedal gas.\n\n'
          'Aplikasi akan menghapus memori adaptasi dasar & mengirim reset ke modul mesin (7E0).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset PCM Sekarang'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.runPcmThrottleReset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final steps = _steps;
    final safeIdx = _currentStepIndex.clamp(0, steps.length - 1);
    final activeStep = steps[safeIdx];

    final ectReading = ctrl.liveReadings['ect'];
    final tpsReading = ctrl.liveReadings['tps'];
    final rpmReading = ctrl.liveReadings['rpm'];
    final battReading = ctrl.liveReadings['batt'];

    final isWarm = (ectReading?.value ?? 0) >= 80.0;
    final isLowBattery =
        battReading?.value != null && battReading!.value! < 11.8;

    final canLeavePrep = !activeStep.requiresPrepChecklist ||
        (_chkParked && _chkLoadsOff && _chkIgnitionOn);
    final isLastStep = safeIdx == steps.length - 1;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Throttle Body & Idle Relearn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Panduan otomatis untuk Ford Fiesta, Mazda 2, EcoSport, Focus & mobil bensin drive-by-wire setelah cuci throttle body, ganti aki, atau RPM tidak stabil.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.settings_suggest),
                      label: Text('Matik / Powershift'),
                    ),
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.settings),
                      label: Text('Manual (M/T)'),
                    ),
                  ],
                  selected: {_isAutomaticTransmission},
                  onSelectionChanged: (selection) {
                    setState(() {
                      _isAutomaticTransmission = selection.first;
                      if (_currentStepIndex >= _steps.length) {
                        _syncTimerForStep(_steps.length - 1);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pantauan Sensor Relearn',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (isWarm)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.greenAccent),
                        ),
                        child: const Text(
                          'Suhu Siap ≥80°C',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.greenAccent,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _MiniMetric(
                      label: 'TPS',
                      value: tpsReading?.formattedValue ?? '--',
                      unit: '%',
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: 'ECT',
                      value: ectReading?.formattedValue ?? '--',
                      unit: '°C',
                      highlightColor: isWarm ? Colors.greenAccent : null,
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: 'RPM',
                      value: rpmReading?.formattedValue ?? '--',
                      unit: '',
                    ),
                    const SizedBox(width: 8),
                    _MiniMetric(
                      label: 'Aki',
                      value: battReading?.formattedValue ?? '--',
                      unit: 'V',
                      highlightColor: isLowBattery ? Colors.amber : null,
                    ),
                  ],
                ),
                if (isLowBattery) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Peringatan: Tegangan aki terbaca rendah (< 11.8 V). Pastikan aki sehat agar kalibrasi tidak gagal.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.amber,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (ctrl.isLivePolling)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: cs.error,
                          foregroundColor: cs.onError,
                        ),
                        onPressed: ctrl.stopLivePolling,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop Pantau'),
                      )
                    else
                      FilledButton.tonalIcon(
                        onPressed: (!ctrl.isConnected || ctrl.isBusy)
                            ? null
                            : ctrl.startServiceMonitorPolling,
                        icon: const Icon(Icons.sensors),
                        label: const Text('Pantau Live'),
                      ),
                    OutlinedButton.icon(
                      onPressed: (!ctrl.isConnected ||
                              ctrl.isBusy ||
                              ctrl.isLivePolling)
                          ? null
                          : ctrl.pollServiceSensorsOnce,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Baca 1x'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cs.primary.withValues(alpha: 0.7), width: 1.4),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Langkah ${safeIdx + 1} dari ${steps.length}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      '${(((safeIdx + 1) / steps.length) * 100).round()}%',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: (safeIdx + 1) / steps.length),
                const SizedBox(height: 14),
                Text(
                  activeStep.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(activeStep.instruction, style: theme.textTheme.bodyMedium),
                if (activeStep.safetyWarning != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: cs.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            activeStep.safetyWarning!,
                            style: TextStyle(
                              color: cs.onErrorContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (activeStep.requiresPrepChecklist) ...[
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _chkParked,
                    onChanged: (v) => setState(() => _chkParked = v ?? false),
                    title: const Text('Mobil berhenti & rem tangan ditarik penuh'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _chkLoadsOff,
                    onChanged: (v) => setState(() => _chkLoadsOff = v ?? false),
                    title: const Text('AC, lampu besar, & audio dalam posisi MATI'),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _chkIgnitionOn,
                    onChanged: (v) =>
                        setState(() => _chkIgnitionOn = v ?? false),
                    title: const Text(
                      'Kunci kontak IG-ON (Mesin MATI) & saklar di HS-CAN',
                    ),
                  ),
                ],
                if (activeStep.hasPcmResetButton) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (!ctrl.isConnected || ctrl.isBusy)
                          ? null
                          : _confirmAndRunPcmReset,
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Jalankan Reset PCM (7E0)'),
                    ),
                  ),
                  if (!ctrl.isConnected)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Hubungkan adapter ELM327 / Mode Simulasi jika ingin memakai Reset PCM digital (atau langsung jalankan timer kalibrasi manual di bawah).',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (ctrl.lastPcmResetResult != null) ...[
                    const SizedBox(height: 10),
                    _PcmResetStatusBox(result: ctrl.lastPcmResetResult!),
                  ],
                ],
                if (activeStep.requiresWarmupTarget) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isWarm ? Icons.check_circle : Icons.thermostat,
                          color: isWarm ? Colors.greenAccent : Colors.amber,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ectReading?.value == null
                                ? 'Tekan "Pantau Live" di atas untuk memantau suhu ECT (target ≥ 80°C).'
                                : (isWarm
                                    ? 'Suhu mesin sudah ${ectReading!.formattedValue}°C (≥ 80°C). Siap lanjut ke langkah berikutnya!'
                                    : 'Suhu mesin saat ini ${ectReading!.formattedValue}°C. Tunggu sampai ≥ 80°C sebelum lanjut.'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (activeStep.durationSeconds > 0) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _timerCompleted
                            ? Colors.greenAccent
                            : cs.outlineVariant,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _timerCompleted
                              ? 'Timer Selesai!'
                              : 'Timer Langkah Ini',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: _timerCompleted ? Colors.greenAccent : null,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatDuration(_remainingSeconds),
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: _timerCompleted ? Colors.greenAccent : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (_timerRunning)
                              FilledButton.tonalIcon(
                                onPressed: _pauseTimer,
                                icon: const Icon(Icons.pause),
                                label: const Text('Jeda'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: _remainingSeconds > 0
                                    ? _startTimer
                                    : null,
                                icon: const Icon(Icons.play_arrow),
                                label: Text(
                                  _remainingSeconds ==
                                          activeStep.durationSeconds
                                      ? 'Mulai Timer'
                                      : 'Lanjut',
                                ),
                              ),
                            OutlinedButton.icon(
                              onPressed: _resetTimer,
                              icon: const Icon(Icons.replay),
                              label: const Text('Ulangi Timer'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (safeIdx > 0)
                      OutlinedButton.icon(
                        onPressed: () => _goToStep(safeIdx - 1),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Sebelumnya'),
                      ),
                    const Spacer(),
                    if (!isLastStep)
                      FilledButton.icon(
                        onPressed: canLeavePrep
                            ? () => _goToStep(safeIdx + 1)
                            : null,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Langkah Berikutnya'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Relearn selesai! Lakukan test drive santai 10–15 menit agar adaptasi makin halus.',
                              ),
                            ),
                          );
                          _goToStep(0);
                        },
                        icon: const Icon(Icons.done_all),
                        label: const Text('Selesai & Ulangi'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.unit,
    this.highlightColor,
  });

  final String label;
  final String value;
  final String unit;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlightColor ?? cs.outlineVariant,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelSmall),
            const SizedBox(height: 2),
            Text(
              '$value$unit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                color: highlightColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PcmResetStatusBox extends StatelessWidget {
  const _PcmResetStatusBox({required this.result});

  final PcmResetResult result;

  @override
  Widget build(BuildContext context) {
    final ok = result.ecuResetSucceeded || result.clearedAdaptations;
    final color = ok ? Colors.greenAccent : Colors.amber;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check_circle : Icons.info_outline, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              result.summaryMessage,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
