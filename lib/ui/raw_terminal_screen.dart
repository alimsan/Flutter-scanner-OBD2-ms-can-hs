import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models/terminal_log_entry.dart';
import '../state/obd_app_controller.dart';

/// Layar Raw Terminal ELM327 wajib untuk debugging AT/UDS langsung di mobil.
class RawTerminalScreen extends StatefulWidget {
  const RawTerminalScreen({super.key, required this.controller});

  final ObdAppController controller;

  @override
  State<RawTerminalScreen> createState() => _RawTerminalScreenState();
}

class _RawTerminalScreenState extends State<RawTerminalScreen> {
  final TextEditingController _cmdController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  int _lastLogCount = 0;

  static const List<String> _quickCommands = [
    'AT Z',
    'AT H1',
    'AT S1',
    'AT SP 6',
    'AT SP B',
    'AT SP 5',
    'AT SH 760',
    'AT SH 7B0',
    'AT CRA',
    '19 02 FF',
    '18 00 FF 00',
    '13 80',
    '21 03',
    '03',
  ];

  @override
  void dispose() {
    _cmdController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottomIfNeeded(int count) {
    if (count == _lastLogCount) return;
    _lastLogCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send([String? overrideCmd]) async {
    final text = (overrideCmd ?? _cmdController.text).trim();
    if (text.isEmpty) return;
    if (overrideCmd == null) {
      _cmdController.clear();
    }
    await widget.controller.sendManualCommand(text);
  }

  Future<void> _copyText(String content, String message) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _exportTxt() async {
    try {
      await widget.controller.exportLogsToTxt();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal export log: $e')),
      );
    }
  }

  Color _colorForDirection(LogDirection direction, ColorScheme cs) {
    switch (direction) {
      case LogDirection.tx:
        return Colors.cyanAccent;
      case LogDirection.rx:
        return Colors.greenAccent;
      case LogDirection.info:
        return cs.onSurfaceVariant;
      case LogDirection.error:
        return Colors.redAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final logs = ctrl.logs;
    _scrollToBottomIfNeeded(logs.length);
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                onPressed: logs.isEmpty
                    ? null
                    : () => _copyText(
                          ctrl.buildPlainTextLogs(),
                          'Semua log berhasil disalin.',
                        ),
                icon: const Icon(Icons.copy_all, size: 18),
                label: const Text('Copy All Logs'),
              ),
              OutlinedButton.icon(
                onPressed: () => _copyText(
                  ctrl.buildFieldReportTemplate(),
                  'Template Laporan Field Testing disalin.',
                ),
                icon: const Icon(Icons.assignment, size: 18),
                label: const Text('Copy Laporan'),
              ),
              OutlinedButton.icon(
                onPressed: _exportTxt,
                icon: const Icon(Icons.upload_file, size: 18),
                label: const Text('Export .txt'),
              ),
              IconButton(
                tooltip: 'Bersihkan log',
                onPressed: logs.isEmpty ? null : ctrl.clearLogs,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: _quickCommands.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final cmd = _quickCommands[index];
              return ActionChip(
                label: Text(
                  cmd,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                onPressed: (!ctrl.isConnected || ctrl.isBusy)
                    ? null
                    : () => _send(cmd),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: logs.isEmpty
                ? Center(
                    child: Text(
                      'Belum ada komunikasi TX/RX.\nHubungkan adapter lalu kirim perintah AT atau jalankan Scan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      final entry = logs[index];
                      return SelectableText(
                        entry.formattedLine,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          height: 1.35,
                          color: _colorForDirection(entry.direction, cs),
                        ),
                      );
                    },
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cmdController,
                  enabled: ctrl.isConnected && !ctrl.isBusy,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: ctrl.isConnected
                        ? 'Kirim perintah AT / UDS (misal: 19 02 FF)'
                        : 'Hubungkan adapter untuk mengirim perintah',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  style: const TextStyle(fontFamily: 'monospace'),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: (ctrl.isConnected && !ctrl.isBusy) ? _send : null,
                child: const Text('Kirim'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
