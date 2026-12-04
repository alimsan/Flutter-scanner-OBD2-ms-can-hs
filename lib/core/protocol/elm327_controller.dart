import 'dart:async';

import '../bluetooth/obd_connection.dart';
import '../models/dtc_result.dart';
import '../models/ecu_module.dart';
import '../models/terminal_log_entry.dart';
import 'dtc_parser.dart';

/// Hasil pemindaian satu modul ECU beserta info diagnostik (misal NO DATA atau NRC).
class ModuleScanOutcome {
  const ModuleScanOutcome({
    required this.module,
    required this.dtcs,
    required this.rawResponse,
    required this.succeeded,
    this.diagnosticNote,
    this.negativeResponseCode,
  });

  final EcuModule module;
  final List<DtcResult> dtcs;
  final String rawResponse;
  final bool succeeded;
  final String? diagnosticNote;
  final String? negativeResponseCode;
}

/// Hasil eksekusi reset PCM (7E0) untuk membantu proses Throttle Body Relearn.
class PcmResetResult {
  const PcmResetResult({
    required this.clearedAdaptations,
    required this.extendedSessionOpened,
    required this.ecuResetSucceeded,
    required this.summaryMessage,
    this.resetMethod,
  });

  final bool clearedAdaptations;
  final bool extendedSessionOpened;
  final bool ecuResetSucceeded;
  final String? resetMethod;
  final String summaryMessage;
}

/// Controller antrean perintah AT & UDS untuk adapter ELM327.
/// Menjamin hanya satu perintah yang aktif pada satu waktu dan menunggu prompt `>`.
class Elm327Controller {
  Elm327Controller(this._connection) {
    _dataSubscription = _connection.dataStream.listen(_onDataReceived);
  }

  static const int maxLogEntries = 2000;

  final ObdConnectionInterface _connection;
  final StreamController<TerminalLogEntry> _logController =
      StreamController<TerminalLogEntry>.broadcast();
  final List<TerminalLogEntry> _logs = <TerminalLogEntry>[];

  StreamSubscription<String>? _dataSubscription;
  Future<void> _commandQueue = Future<void>.value();
  Completer<String>? _activeCompleter;
  final StringBuffer _rxBuffer = StringBuffer();
  String? _activeTxHeader;
  String? _activeRxFilter;

  Stream<TerminalLogEntry> get logStream => _logController.stream;

  List<TerminalLogEntry> get logs => List<TerminalLogEntry>.unmodifiable(_logs);

  void clearLogs() {
    _logs.clear();
  }

  void addInfoLog(String message, {bool isError = false}) {
    _appendLog(
      TerminalLogEntry(
        timestamp: DateTime.now(),
        direction: isError ? LogDirection.error : LogDirection.info,
        message: message,
      ),
    );
  }

  void _appendLog(TerminalLogEntry entry) {
    _logs.add(entry);
    if (_logs.length > maxLogEntries) {
      _logs.removeAt(0);
    }
    if (!_logController.isClosed) {
      _logController.add(entry);
    }
  }

  void _onDataReceived(String chunk) {
    final completer = _activeCompleter;
    if (completer == null || completer.isCompleted) return;

    _rxBuffer.write(chunk);
    final current = _rxBuffer.toString();
    if (current.contains('>')) {
      final clean = current.replaceAll('>', '').trim();
      _rxBuffer.clear();
      completer.complete(clean);
    }
  }

  /// Mengirim satu perintah AT/OBD/UDS ke ELM327 dengan akhiran `\r` secara terantre.
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(seconds: 5),
    bool recordLog = true,
  }) {
    final nextTask = _commandQueue.then(
      (_) => _executeCommand(command, timeout: timeout, recordLog: recordLog),
    );
    _commandQueue = nextTask.then((_) {}, onError: (_) {});
    return nextTask;
  }

  Future<String> _executeCommand(
    String command, {
    required Duration timeout,
    required bool recordLog,
  }) async {
    if (_connection.state != ObdConnectionState.connected) {
      throw StateError('Adapter ELM327 belum terhubung.');
    }

    final cleanCmd = command.trim();
    _rxBuffer.clear();
    final completer = Completer<String>();
    _activeCompleter = completer;

    if (recordLog) {
      _appendLog(
        TerminalLogEntry(
          timestamp: DateTime.now(),
          direction: LogDirection.tx,
          message: cleanCmd,
        ),
      );
    }

    try {
      await _connection.write('$cleanCmd\r');
      final response = await completer.future.timeout(timeout);
      if (recordLog) {
        final loggedResponse = response.isEmpty ? '(kosong)' : response;
        for (final line in loggedResponse.split(RegExp(r'[\r\n]+'))) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          _appendLog(
            TerminalLogEntry(
              timestamp: DateTime.now(),
              direction: LogDirection.rx,
              message: trimmed,
            ),
          );
        }
      }
      return response;
    } on TimeoutException {
      final partial = _rxBuffer.toString().trim();
      _rxBuffer.clear();
      _appendLog(
        TerminalLogEntry(
          timestamp: DateTime.now(),
          direction: LogDirection.error,
          message: 'Timeout menunggu prompt ">" untuk "$cleanCmd"'
              '${partial.isNotEmpty ? ' (parsial: $partial)' : ''}',
        ),
      );
      throw TimeoutException(
        'Adapter tidak merespons perintah "$cleanCmd" dalam ${timeout.inSeconds} detik.',
      );
    } catch (e) {
      _rxBuffer.clear();
      _appendLog(
        TerminalLogEntry(
          timestamp: DateTime.now(),
          direction: LogDirection.error,
          message: 'Gagal kirim "$cleanCmd": $e',
        ),
      );
      rethrow;
    } finally {
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
    }
  }

  /// Menghapus cache header aktif agar perintah Live Data berikutnya mengirim ulang AT SH / AT CRA.
  void resetHeaderCache() {
    _activeTxHeader = null;
    _activeRxFilter = null;
  }

  /// Membaca PID / DID mentah dengan caching header TX/RX agar polling Live Data lebih cepat.
  Future<String> readRawPid({
    required String txHeader,
    String? rxHeader,
    required String command,
    Duration timeout = const Duration(seconds: 4),
    bool recordLog = true,
  }) async {
    final normalizedTx = txHeader.trim().toUpperCase();
    if (normalizedTx != 'AT') {
      if (_activeTxHeader != normalizedTx) {
        await sendCommand(
          'AT SH $normalizedTx',
          timeout: timeout,
          recordLog: recordLog,
        );
        _activeTxHeader = normalizedTx;
      }

      final normalizedRx = (rxHeader != null && rxHeader.trim().isNotEmpty)
          ? rxHeader.trim().toUpperCase()
          : '';
      if (_activeRxFilter != normalizedRx) {
        await sendCommand(
          normalizedRx.isEmpty ? 'AT CRA' : 'AT CRA $normalizedRx',
          timeout: timeout,
          recordLog: recordLog,
        );
        _activeRxFilter = normalizedRx;
      }
    }

    return sendCommand(command, timeout: timeout, recordLog: recordLog);
  }

  /// Handshake wajib ELM327: AT Z -> AT E0 -> AT L0 -> AT S0/S1 -> AT H1 -> AT CAF1 -> AT CFC1.
  Future<String> initializeAdapter({bool spacesOff = true}) async {
    resetHeaderCache();
    addInfoLog('Memulai inisialisasi adapter ELM327...');
    final versionResp = await sendCommand(
      'AT Z',
      timeout: const Duration(seconds: 6),
    );

    final initCommands = <String>[
      'AT E0',
      'AT L0',
      spacesOff ? 'AT S0' : 'AT S1',
      'AT H1',
      'AT CAF1',
      'AT CFC1',
    ];

    for (final cmd in initCommands) {
      await sendCommand(cmd);
    }

    final version = versionResp
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => 'ELM327 Ready');
    addInfoLog('Handshake selesai: $version');
    return version;
  }

  /// Memilih protokol jalur CAN (`AT SP 6` untuk HS-CAN atau `AT SP B` untuk MS-CAN).
  Future<String> selectCanBus(CanBusType bus) async {
    resetHeaderCache();
    addInfoLog('Mengatur jalur ${bus.label} (${bus.protocolCommand})...');
    return sendCommand(bus.protocolCommand);
  }

  /// Memindai satu modul ECU (Standard OBD-II atau UDS Service 0x19).
  Future<ModuleScanOutcome> scanModule(EcuModule module) async {
    resetHeaderCache();
    addInfoLog(
      'Scan ${module.name} [TX ${module.txHeader}'
      '${module.useRxFilter && module.rxHeader != null ? ' / RX ${module.rxHeader}' : ''}]',
    );

    if (module.protocol == DiagnosticProtocol.obd2) {
      return _scanObd2Module(module);
    }

    // Protokol UDS (ISO 14229)
    await sendCommand('AT SH ${module.txHeader}');
    if (module.useRxFilter &&
        module.rxHeader != null &&
        module.rxHeader!.trim().isNotEmpty) {
      await sendCommand('AT CRA ${module.rxHeader!.trim()}');
    } else {
      await sendCommand('AT CRA');
    }

    try {
      const udsQueries = ['19 02 FF', '19 02 8F', '19 02 09'];
      String lastRaw = '';
      String? lastNrc;

      for (final query in udsQueries) {
        final raw = await sendCommand(
          query,
          timeout: const Duration(seconds: 8),
        );
        lastRaw = raw;

        final nrc = DtcParser.extractUdsNegativeResponseCode(raw);
        if (nrc != null) {
          lastNrc = nrc;
          addInfoLog(
            'UDS NRC 0x$nrc untuk "$query", mencoba fallback sub-mask berikutnya...',
          );
          continue;
        }

        if (DtcParser.isNoDataOrError(raw)) {
          continue;
        }

        final dtcs = DtcParser.parseUdsResponse(raw, moduleName: module.name);
        return ModuleScanOutcome(
          module: module,
          dtcs: dtcs,
          rawResponse: raw,
          succeeded: true,
        );
      }

      // Fallback KWP2000-over-CAN untuk Toyota / Daihatsu (18 00 FF 00 -> 13 80).
      addInfoLog(
        'Mencoba fallback KWP2000 (18 00 FF 00 / 13 80) pada ${module.txHeader}...',
      );
      final kwp18Raw = await sendCommand(
        '18 00 FF 00',
        timeout: const Duration(seconds: 8),
      );
      lastRaw = kwp18Raw;
      final nrc18 = DtcParser.extractUdsNegativeResponseCode(
        kwp18Raw,
        serviceId: 0x18,
      );
      if (nrc18 == null && DtcParser.hasPositiveSid(kwp18Raw, 0x58)) {
        final dtcs = DtcParser.parseKwp18Response(
          kwp18Raw,
          moduleName: module.name,
        );
        return ModuleScanOutcome(
          module: module,
          dtcs: dtcs,
          rawResponse: kwp18Raw,
          succeeded: true,
        );
      }
      if (nrc18 != null) lastNrc = nrc18;

      final kwp13Raw = await sendCommand(
        '13 80',
        timeout: const Duration(seconds: 8),
      );
      lastRaw = kwp13Raw;
      final nrc13 = DtcParser.extractUdsNegativeResponseCode(
        kwp13Raw,
        serviceId: 0x13,
      );
      if (nrc13 == null && DtcParser.hasPositiveSid(kwp13Raw, 0x53)) {
        final dtcs = DtcParser.parseKwp13Response(
          kwp13Raw,
          moduleName: module.name,
        );
        return ModuleScanOutcome(
          module: module,
          dtcs: dtcs,
          rawResponse: kwp13Raw,
          succeeded: true,
        );
      }
      if (nrc13 != null) lastNrc = nrc13;

      final note = lastNrc != null
          ? 'Modul menolak permintaan UDS (NRC 0x$lastNrc). Coba nonaktifkan AT CRA atau gunakan terminal manual.'
          : 'NO DATA dari ${module.name} (${module.txHeader}). Cek saklar fisik ${module.busType.label}, coba matikan filter AT CRA, atau sesuaikan CAN ID merek mobil.';

      return ModuleScanOutcome(
        module: module,
        dtcs: const [],
        rawResponse: lastRaw,
        succeeded: false,
        negativeResponseCode: lastNrc,
        diagnosticNote: note,
      );
    } finally {
      // Reset filter RX agar tidak mengganggu scan modul berikutnya.
      try {
        await sendCommand('AT CRA');
      } catch (_) {}
      resetHeaderCache();
    }
  }

  Future<ModuleScanOutcome> _scanObd2Module(EcuModule module) async {
    Future<({List<DtcResult> dtcs, String raw, bool failed})> queryHeader(
      String txHeader,
      String? rxHeader, {
      bool isKLine = false,
    }) async {
      if (!isKLine) {
        if (rxHeader != null && rxHeader.isNotEmpty) {
          await sendCommand('AT CRA $rxHeader');
        } else {
          await sendCommand('AT CRA');
        }
        await sendCommand('AT SH $txHeader');
      }

      final storedRaw = await sendCommand(
        '03',
        timeout: const Duration(seconds: 7),
      );
      final pendingRaw = await sendCommand(
        '07',
        timeout: const Duration(seconds: 7),
      );

      final storedDtcs = DtcParser.parseObd2Response(
        storedRaw,
        moduleName: module.name,
        expectedService: 0x43,
        statusLabel: 'Stored',
      );
      final pendingDtcs = DtcParser.parseObd2Response(
        pendingRaw,
        moduleName: module.name,
        expectedService: 0x47,
        statusLabel: 'Pending',
      );

      final combined = <DtcResult>[...storedDtcs];
      for (final p in pendingDtcs) {
        final alreadyExists = combined.any(
          (s) => s.code == p.code && s.sourceCanId == p.sourceCanId,
        );
        if (!alreadyExists) {
          combined.add(p);
        }
      }

      final combinedRaw = '$storedRaw\n$pendingRaw'.trim();
      final bothFailed = DtcParser.isNoDataOrError(storedRaw) &&
          DtcParser.isNoDataOrError(pendingRaw);

      return (dtcs: combined, raw: combinedRaw, failed: bothFailed);
    }

    try {
      if (module.busType == CanBusType.kwpFast) {
        final attempt = await queryHeader(module.txHeader, null, isKLine: true);
        return ModuleScanOutcome(
          module: module,
          dtcs: attempt.dtcs,
          rawResponse: attempt.raw,
          succeeded: !attempt.failed,
          diagnosticNote: attempt.failed
              ? 'ECU KWP2000 tidak merespons. Pastikan kunci kontak IG-ON dan protokol KWP2000 (AT SP 5) cocok dengan kendaraan.'
              : null,
        );
      }

      var attempt = await queryHeader(module.txHeader, null);

      // Fallback otomatis dari broadcast 7DF ke fisik PCM 7E0 bila NO DATA.
      if (attempt.failed && module.txHeader.toUpperCase() == '7DF') {
        addInfoLog(
          'Broadcast 7DF mengembalikan NO DATA, mencoba alamat fisik PCM 7E0...',
        );
        attempt = await queryHeader('7E0', '7E8');
      }

      return ModuleScanOutcome(
        module: module,
        dtcs: attempt.dtcs,
        rawResponse: attempt.raw,
        succeeded: !attempt.failed,
        diagnosticNote: attempt.failed
            ? 'ECU tidak merespons (NO DATA / CAN ERROR). Pastikan kunci kontak IG-ON dan saklar di posisi ${module.busType.label}.'
            : null,
      );
    } finally {
      if (module.busType != CanBusType.kwpFast) {
        try {
          await sendCommand('AT CRA');
        } catch (_) {}
      }
      resetHeaderCache();
    }
  }

  /// Menghapus DTC pada modul (`04` untuk OBD-II, `14 FF FF FF` -> `14 FF 00` -> `14` untuk UDS/KWP).
  Future<String> clearModuleDtcs(EcuModule module) async {
    resetHeaderCache();
    addInfoLog('Menghapus DTC pada ${module.name} (${module.txHeader})...');
    if (module.protocol == DiagnosticProtocol.obd2) {
      if (module.busType != CanBusType.kwpFast) {
        await sendCommand('AT SH ${module.txHeader}');
        await sendCommand('AT CRA');
      }
      return sendCommand('04', timeout: const Duration(seconds: 7));
    }

    await sendCommand('AT SH ${module.txHeader}');
    if (module.useRxFilter &&
        module.rxHeader != null &&
        module.rxHeader!.trim().isNotEmpty) {
      await sendCommand('AT CRA ${module.rxHeader!.trim()}');
    } else {
      await sendCommand('AT CRA');
    }

    try {
      const clearCommands = ['14 FF FF FF', '14 FF 00', '14'];
      String lastResp = '';
      for (final cmd in clearCommands) {
        final resp = await sendCommand(
          cmd,
          timeout: const Duration(seconds: 7),
        );
        lastResp = resp;
        final nrc = DtcParser.extractUdsNegativeResponseCode(
          resp,
          serviceId: 0x14,
        );
        if (nrc == null && !DtcParser.isNoDataOrError(resp)) {
          return resp;
        }
      }
      return lastResp;
    } finally {
      try {
        await sendCommand('AT CRA');
      } catch (_) {}
    }
  }

  /// Menjalankan Clear Adaptasi dasar (14 FF FF FF / 04) + UDS ECU Reset (11 01 -> 11 03)
  /// pada PCM 7E0 sebelum melakukan siklus Throttle Body & Idle Relearn.
  Future<PcmResetResult> resetPcmForThrottleRelearn({
    String txHeader = '7E0',
    String rxHeader = '7E8',
  }) async {
    resetHeaderCache();
    addInfoLog('Memulai Reset PCM ($txHeader) untuk Throttle Body Relearn...');
    await sendCommand('AT SH $txHeader');
    await sendCommand('AT CRA $rxHeader');

    var cleared = false;
    var extendedSession = false;
    var ecuResetOk = false;
    String? resetMethod;

    try {
      // 1. Clear DTC & adaptasi dasar (UDS 14 FF FF FF, fallback ke OBD-II 04).
      final clearUds = await sendCommand(
        '14 FF FF FF',
        timeout: const Duration(seconds: 6),
      );
      if (DtcParser.hasPositiveSid(clearUds, 0x54)) {
        cleared = true;
      } else {
        final clearObd = await sendCommand(
          '04',
          timeout: const Duration(seconds: 6),
        );
        if (DtcParser.hasPositiveSid(clearObd, 0x44)) {
          cleared = true;
        }
      }

      // 2. Buka Extended Diagnostic Session (10 03).
      final sessResp = await sendCommand(
        '10 03',
        timeout: const Duration(seconds: 5),
      );
      if (DtcParser.hasPositiveSid(sessResp, 0x50)) {
        extendedSession = true;
      }

      // 3. Coba Hard Reset (11 01), fallback ke Soft Reset (11 03).
      final hardResp = await sendCommand(
        '11 01',
        timeout: const Duration(seconds: 6),
      );
      if (DtcParser.hasPositiveSid(hardResp, 0x51)) {
        ecuResetOk = true;
        resetMethod = 'Hard Reset (11 01)';
      } else {
        final softResp = await sendCommand(
          '11 03',
          timeout: const Duration(seconds: 6),
        );
        if (DtcParser.hasPositiveSid(softResp, 0x51)) {
          ecuResetOk = true;
          resetMethod = 'Soft Reset (11 03)';
        }
      }

      final String summary;
      if (ecuResetOk && cleared) {
        summary =
            'Reset PCM berhasil ($resetMethod) dan adaptasi dasar dibersihkan. Lanjutkan tunggu timer kalibrasi throttle.';
      } else if (ecuResetOk) {
        summary =
            'PCM berhasil di-reboot ($resetMethod). Lanjutkan ke tahap kalibrasi berikutnya.';
      } else if (cleared) {
        summary =
            'Clear adaptasi dasar berhasil, namun ECU membatasi perintah ECU Reset (11 xx). Tetap aman lanjut ke siklus kalibrasi manual.';
      } else {
        summary =
            'PCM ($txHeader) tidak merespons reset digital. Pastikan kunci IG-ON (mesin MATI) & saklar HS-CAN, atau lanjutkan siklus kalibrasi manual.';
      }

      return PcmResetResult(
        clearedAdaptations: cleared,
        extendedSessionOpened: extendedSession,
        ecuResetSucceeded: ecuResetOk,
        resetMethod: resetMethod,
        summaryMessage: summary,
      );
    } finally {
      try {
        await sendCommand('AT CRA');
      } catch (_) {}
      resetHeaderCache();
    }
  }

  Future<void> dispose() async {
    await _dataSubscription?.cancel();
    await _logController.close();
  }
}
