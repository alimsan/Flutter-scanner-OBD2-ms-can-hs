import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/bluetooth/bt_classic_service.dart';
import '../core/bluetooth/mock_obd_connection.dart';
import '../core/bluetooth/obd_connection.dart';
import '../core/models/dtc_result.dart';
import '../core/models/ecu_module.dart';
import '../core/models/live_sensor.dart';
import '../core/models/terminal_log_entry.dart';
import '../core/protocol/elm327_controller.dart';
import '../core/protocol/live_data_parser.dart';

/// State utama aplikasi OBD-II Scanner yang menghubungkan UI, Bluetooth, dan ELM327.
class ObdAppController extends ChangeNotifier {
  ObdAppController({ObdConnectionInterface? initialConnection})
      : _connection = initialConnection ?? BtClassicService() {
    _elmController = Elm327Controller(_connection);
    _attachConnectionListeners();
    _modules = List<EcuModule>.from(
      EcuModule.presetsForBrand(VehicleBrandPreset.fordMazda),
    );
  }

  ObdConnectionInterface _connection;
  late Elm327Controller _elmController;
  StreamSubscription<ObdConnectionState>? _connStateSub;
  StreamSubscription<TerminalLogEntry>? _logSub;

  VehicleBrandPreset _selectedBrand = VehicleBrandPreset.fordMazda;
  late List<EcuModule> _modules;
  CanBusType _activeBus = CanBusType.hsCan;
  List<ObdDevice> _pairedDevices = const [];
  bool _isBusy = false;
  bool _isSimulationMode = false;
  bool _spacesOff = true;
  String? _busyMessage;
  String? _adapterVersion;
  String? _lastError;
  final Map<String, ModuleScanOutcome> _scanOutcomes = {};
  List<LiveSensorSpec> _liveSpecs = LiveSensorSpec.defaultSpecs();
  final Map<String, LiveSensorReading> _liveReadings = {};
  final Map<String, String> _resolvedLiveCommand = {};
  final Set<String> _unsupportedLiveIds = {};
  bool _isLivePolling = false;
  LiveSensorFilter _liveFilter = LiveSensorFilter.all;
  PcmResetResult? _lastPcmResetResult;

  ObdConnectionInterface get connection => _connection;
  Elm327Controller get elm => _elmController;
  ObdConnectionState get connectionState => _connection.state;
  bool get isConnected => _connection.state == ObdConnectionState.connected;
  bool get isBusy => _isBusy;
  bool get isSimulationMode => _isSimulationMode;
  bool get spacesOff => _spacesOff;
  String? get busyMessage => _busyMessage;
  String? get adapterVersion => _adapterVersion;
  String? get lastError => _lastError;
  CanBusType get activeBus => _activeBus;
  VehicleBrandPreset get selectedBrand => _selectedBrand;
  List<ObdDevice> get pairedDevices => List.unmodifiable(_pairedDevices);
  List<EcuModule> get modules => List.unmodifiable(_modules);
  List<EcuModule> get modulesForActiveBus =>
      _modules.where((m) => m.busType == _activeBus).toList();
  List<TerminalLogEntry> get logs => _elmController.logs;
  Map<String, ModuleScanOutcome> get scanOutcomes =>
      Map.unmodifiable(_scanOutcomes);
  List<LiveSensorSpec> get liveSpecs => List.unmodifiable(_liveSpecs);
  Map<String, LiveSensorReading> get liveReadings =>
      Map.unmodifiable(_liveReadings);
  bool get isLivePolling => _isLivePolling;
  LiveSensorFilter get liveFilter => _liveFilter;
  PcmResetResult? get lastPcmResetResult => _lastPcmResetResult;

  List<LiveSensorSpec> get serviceMonitorSpecs => _liveSpecs
      .where((s) => const {'tps', 'ect', 'rpm', 'batt'}.contains(s.id))
      .toList();

  List<LiveSensorSpec> get filteredLiveSpecs {
    switch (_liveFilter) {
      case LiveSensorFilter.all:
        return liveSpecs;
      case LiveSensorFilter.engine:
        return _liveSpecs
            .where((s) => s.category == LiveSensorCategory.engine)
            .toList();
      case LiveSensorFilter.wheels:
        return _liveSpecs
            .where((s) => s.category == LiveSensorCategory.wheels)
            .toList();
    }
  }

  List<DtcResult> get allDtcs {
    final list = <DtcResult>[];
    for (final outcome in _scanOutcomes.values) {
      list.addAll(outcome.dtcs);
    }
    return list;
  }

  void _attachConnectionListeners() {
    _connStateSub?.cancel();
    _logSub?.cancel();

    _connStateSub = _connection.stateStream.listen((state) {
      if (state == ObdConnectionState.disconnected) {
        _adapterVersion = null;
        _isLivePolling = false;
      }
      notifyListeners();
    });

    _logSub = _elmController.logStream.listen((_) {
      notifyListeners();
    });
  }

  Future<void> _switchTransport(
    ObdConnectionInterface newConnection, {
    required bool isSimulation,
  }) async {
    final oldElm = _elmController;
    final oldConn = _connection;

    _connStateSub?.cancel();
    _logSub?.cancel();

    await oldElm.dispose();
    await oldConn.dispose();

    _connection = newConnection;
    _elmController = Elm327Controller(_connection);
    _isSimulationMode = isSimulation;
    _adapterVersion = null;
    _lastError = null;
    _attachConnectionListeners();
    notifyListeners();
  }

  void _setBusy(bool busy, [String? message]) {
    _isBusy = busy;
    _busyMessage = busy ? message : null;
    notifyListeners();
  }

  /// Memuat daftar perangkat Bluetooth Classic yang sudah dipairing di Android.
  Future<void> refreshPairedDevices() async {
    _lastError = null;
    _setBusy(true, 'Memeriksa izin & perangkat Bluetooth...');
    try {
      if (_isSimulationMode) {
        await _switchTransport(BtClassicService(), isSimulation: false);
      }
      _pairedDevices = await _connection.getPairedDevices();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _setBusy(false);
    }
  }

  /// Menghubungkan ke adapter Bluetooth Classic asli lalu menjalankan handshake ELM327.
  Future<void> connectToDevice(ObdDevice device) async {
    _lastError = null;
    _setBusy(true, 'Menghubungkan ke ${device.name}...');
    try {
      if (_isSimulationMode) {
        await _switchTransport(BtClassicService(), isSimulation: false);
      }
      await _connection.connect(device);
      _unsupportedLiveIds.clear();
      _resolvedLiveCommand.clear();
      _setBusy(true, 'Menjalankan handshake ELM327 (AT Z ... AT CFC1)...');
      _adapterVersion = await _elmController.initializeAdapter(
        spacesOff: _spacesOff,
      );
      await _elmController.selectCanBus(_activeBus);
    } catch (e) {
      _lastError = e.toString();
      await _connection.disconnect();
    } finally {
      _setBusy(false);
    }
  }

  /// Mengaktifkan mode simulasi ELM327 v1.5 tanpa hardware fisik.
  Future<void> startSimulationMode() async {
    _lastError = null;
    _setBusy(true, 'Menyiapkan simulator ELM327 v1.5...');
    try {
      await _switchTransport(MockObdConnection(), isSimulation: true);
      await _connection.connect(MockObdConnection.virtualDevice);
      _unsupportedLiveIds.clear();
      _resolvedLiveCommand.clear();
      _adapterVersion = await _elmController.initializeAdapter(
        spacesOff: _spacesOff,
      );
      await _elmController.selectCanBus(_activeBus);
      _pairedDevices = [MockObdConnection.virtualDevice];
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> disconnect() async {
    stopLivePolling();
    _setBusy(true, 'Memutus koneksi...');
    try {
      await _connection.disconnect();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> reinitializeAdapter({bool? spacesOff}) async {
    if (spacesOff != null) {
      _spacesOff = spacesOff;
    }
    if (!isConnected) {
      notifyListeners();
      return;
    }
    _lastError = null;
    _setBusy(true, 'Mengulang inisialisasi ELM327...');
    try {
      _adapterVersion = await _elmController.initializeAdapter(
        spacesOff: _spacesOff,
      );
      await _elmController.selectCanBus(_activeBus);
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _setBusy(false);
    }
  }

  /// Mengubah jalur CAN aktif (`AT SP 6` HS-CAN atau `AT SP B` MS-CAN).
  Future<void> selectBus(CanBusType bus) async {
    stopLivePolling();
    _activeBus = bus;
    notifyListeners();
    if (!isConnected) return;

    _lastError = null;
    _setBusy(true, 'Mengatur jalur ${bus.label} (${bus.protocolCommand})...');
    try {
      await _elmController.selectCanBus(bus);
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _setBusy(false);
    }
  }

  void setBrandPreset(VehicleBrandPreset preset) {
    stopLivePolling();
    _selectedBrand = preset;
    final presets = EcuModule.presetsForBrand(preset);
    final customModules = _modules.where((m) => m.isCustom).toList();
    _modules = [
      ...presets,
      ...customModules,
    ];

    _liveSpecs = LiveSensorSpec.specsForBrand(preset);
    _liveReadings.clear();
    _resolvedLiveCommand.clear();
    _unsupportedLiveIds.clear();
    notifyListeners();
  }

  void upsertModule(EcuModule module) {
    final idx = _modules.indexWhere((m) => m.id == module.id);
    if (idx >= 0) {
      _modules[idx] = module;
    } else {
      _modules.add(module);
    }
    notifyListeners();
  }

  void removeModule(String id) {
    _modules.removeWhere((m) => m.id == id);
    _scanOutcomes.remove(id);
    notifyListeners();
  }

  /// Memindai satu modul ECU dan menyimpan hasilnya.
  Future<ModuleScanOutcome?> scanModule(EcuModule module) async {
    stopLivePolling();
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return null;
    }

    _lastError = null;
    if (module.busType != _activeBus) {
      _activeBus = module.busType;
      await _elmController.selectCanBus(_activeBus);
    }

    _setBusy(true, 'Memindai ${module.name} (${module.txHeader})...');
    try {
      final outcome = await _elmController.scanModule(module);
      _scanOutcomes[module.id] = outcome;
      return outcome;
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _setBusy(false);
    }
  }

  /// Memindai semua modul pada bus CAN yang sedang aktif (HS-CAN atau MS-CAN).
  Future<void> scanAllForActiveBus() async {
    stopLivePolling();
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return;
    }

    _lastError = null;
    final targets = modulesForActiveBus;
    _setBusy(true, 'Menyiapkan pemindaian ${targets.length} modul ${_activeBus.label}...');
    try {
      await _elmController.selectCanBus(_activeBus);
      for (var i = 0; i < targets.length; i++) {
        final module = targets[i];
        _setBusy(
          true,
          'Memindai (${i + 1}/${targets.length}): ${module.name}...',
        );
        final outcome = await _elmController.scanModule(module);
        _scanOutcomes[module.id] = outcome;
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> scanEngineQuick() async {
    final engine = _modules.firstWhere(
      (m) => m.protocol == DiagnosticProtocol.obd2,
      orElse: () => _modules.first,
    );
    await scanModule(engine);
  }

  Future<void> scanAbsQuick() async {
    final abs = _modules.firstWhere(
      (m) => m.shortName.toUpperCase().contains('ABS'),
      orElse: () => _modules.first,
    );
    await scanModule(abs);
  }

  Future<String?> clearModuleDtcs(EcuModule module) async {
    stopLivePolling();
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return null;
    }
    _lastError = null;
    _setBusy(true, 'Menghapus DTC ${module.name}...');
    try {
      if (module.busType != _activeBus) {
        _activeBus = module.busType;
        await _elmController.selectCanBus(_activeBus);
      }
      final resp = await _elmController.clearModuleDtcs(module);
      final outcome = await _elmController.scanModule(module);
      _scanOutcomes[module.id] = outcome;
      return resp;
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _setBusy(false);
    }
  }

  void setLiveFilter(LiveSensorFilter filter) {
    _liveFilter = filter;
    notifyListeners();
  }

  void updateLiveSpec(LiveSensorSpec updated) {
    final idx = _liveSpecs.indexWhere((s) => s.id == updated.id);
    if (idx >= 0) {
      _liveSpecs[idx] = updated;
      _resolvedLiveCommand.remove(updated.id);
      _unsupportedLiveIds.remove(updated.id);
      _liveReadings.remove(updated.id);
      notifyListeners();
    }
  }

  /// Membaca semua sensor pada filter aktif satu kali.
  Future<void> pollLiveOnce() async {
    await _runSinglePoll(
      filteredLiveSpecs,
      busyMessage: 'Membaca sensor realtime...',
    );
  }

  /// Membaca 4 sensor penting Throttle Relearn (TPS, ECT, RPM, Aki) satu kali.
  Future<void> pollServiceSensorsOnce() async {
    await _runSinglePoll(
      serviceMonitorSpecs,
      busyMessage: 'Membaca TPS, ECT, RPM & Aki...',
    );
  }

  Future<void> _runSinglePoll(
    List<LiveSensorSpec> specs, {
    required String busyMessage,
  }) async {
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return;
    }
    if (_isBusy) return;

    _lastError = null;
    _unsupportedLiveIds.clear();
    if (_activeBus != CanBusType.hsCan) {
      _activeBus = CanBusType.hsCan;
      await _elmController.selectCanBus(CanBusType.hsCan);
    }

    _setBusy(true, busyMessage);
    try {
      await _readLiveCycle(
        overrideSpecs: specs,
        recordLog: true,
        includeSlowSensors: true,
      );
    } catch (e) {
      _lastError = e.toString();
    } finally {
      try {
        await _elmController.sendCommand('AT CRA');
      } catch (_) {}
      _elmController.resetHeaderCache();
      _setBusy(false);
    }
  }

  /// Memulai polling realtime berkelanjutan sampai pengguna menekan Stop atau putus koneksi.
  Future<void> startLivePolling() async {
    await _runPollingLoop(() => filteredLiveSpecs);
  }

  /// Memulai polling realtime khusus sensor Relearn (TPS, ECT, RPM, Aki).
  Future<void> startServiceMonitorPolling() async {
    await _runPollingLoop(() => serviceMonitorSpecs);
  }

  Future<void> _runPollingLoop(
    List<LiveSensorSpec> Function() specsProvider,
  ) async {
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return;
    }
    if (_isLivePolling || _isBusy) return;

    _lastError = null;
    _isLivePolling = true;
    notifyListeners();

    try {
      if (_activeBus != CanBusType.hsCan) {
        _activeBus = CanBusType.hsCan;
        await _elmController.selectCanBus(CanBusType.hsCan);
      }

      // Aktifkan Adaptive Timing Aggressive agar polling realtime lebih responsif.
      try {
        await _elmController.sendCommand('AT AT2', recordLog: false);
      } catch (_) {}

      var cycle = 0;
      while (_isLivePolling && isConnected) {
        await _readLiveCycle(
          overrideSpecs: specsProvider(),
          recordLog: false,
          includeSlowSensors: cycle % 5 == 0,
        );
        cycle++;
        if (!_isLivePolling || !isConnected) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    } catch (e) {
      _lastError = e.toString();
      _isLivePolling = false;
    } finally {
      _isLivePolling = false;
      try {
        if (isConnected) {
          await _elmController.sendCommand('AT AT1', recordLog: false);
          await _elmController.sendCommand('AT CRA', recordLog: false);
        }
      } catch (_) {}
      _elmController.resetHeaderCache();
      notifyListeners();
    }
  }

  /// Menjalankan Reset PCM (7E0) untuk membantu kalibrasi ulang Throttle Body.
  Future<PcmResetResult?> runPcmThrottleReset() async {
    stopLivePolling();
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return null;
    }

    _lastError = null;
    _setBusy(true, 'Menjalankan Reset PCM (7E0) untuk Throttle Relearn...');
    try {
      if (_activeBus != CanBusType.hsCan) {
        _activeBus = CanBusType.hsCan;
        await _elmController.selectCanBus(CanBusType.hsCan);
      }
      final result = await _elmController.resetPcmForThrottleRelearn();
      _lastPcmResetResult = result;
      return result;
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _setBusy(false);
    }
  }

  void stopLivePolling() {
    if (!_isLivePolling) return;
    _isLivePolling = false;
    notifyListeners();
  }

  Future<void> _readLiveCycle({
    List<LiveSensorSpec>? overrideSpecs,
    bool recordLog = true,
    bool includeSlowSensors = true,
  }) async {
    final specs = List<LiveSensorSpec>.from(overrideSpecs ?? filteredLiveSpecs);
    // Cache respons dalam satu siklus agar block PID yang sama (misal Toyota 7B0 Mode 21 03)
    // cukup dikirim 1 kali untuk keempat sensor roda.
    final cycleCache = <String, String>{};
    var updatedAny = false;

    for (final spec in specs) {
      if (!isConnected) break;
      if (_unsupportedLiveIds.contains(spec.id)) continue;
      if (!includeSlowSensors &&
          spec.isSlowChanging &&
          _liveReadings.containsKey(spec.id)) {
        continue;
      }

      final cachedCmd = _resolvedLiveCommand[spec.id];
      final candidates = cachedCmd != null
          ? <String>[cachedCmd]
          : spec.commands;

      LiveSensorReading? finalReading;
      for (final cmd in candidates) {
        if (!isConnected) break;
        final cacheKey = '${spec.txHeader}|${spec.rxHeader ?? ''}|$cmd';
        final raw = cycleCache[cacheKey] ??
            await _elmController.readRawPid(
              txHeader: spec.txHeader,
              rxHeader: spec.rxHeader,
              command: cmd,
              timeout: const Duration(seconds: 3),
              recordLog: recordLog,
            );
        cycleCache[cacheKey] = raw;

        var parsed = LiveDataParser.parseSensorResponse(spec, cmd, raw);

        // Fallback broadcast 7DF untuk OIT 01 5C jika modul selain 7E0 yang menyediakannya.
        if (!parsed.isSupported &&
            spec.id == 'oit' &&
            cmd == '01 5C' &&
            spec.txHeader.toUpperCase() != '7DF') {
          final broadcastRaw = await _elmController.readRawPid(
            txHeader: '7DF',
            rxHeader: null,
            command: '01 5C',
            timeout: const Duration(seconds: 3),
            recordLog: recordLog,
          );
          final broadcastParsed = LiveDataParser.parseSensorResponse(
            spec,
            '01 5C',
            broadcastRaw,
          );
          if (broadcastParsed.isSupported) {
            parsed = broadcastParsed;
          }
        }

        finalReading = parsed;
        if (parsed.isSupported) {
          _resolvedLiveCommand[spec.id] = cmd;
          break;
        }
      }

      if (finalReading != null) {
        _liveReadings[spec.id] = finalReading;
        updatedAny = true;
        if (!finalReading.isSupported && cachedCmd == null) {
          _unsupportedLiveIds.add(spec.id);
        }
      }
    }

    if (updatedAny) {
      notifyListeners();
    }
  }

  Future<String?> sendManualCommand(String command) async {
    stopLivePolling();
    if (!isConnected) {
      _lastError = 'Adapter belum terhubung.';
      notifyListeners();
      return null;
    }
    if (command.trim().isEmpty) return null;
    _lastError = null;
    _setBusy(true, 'Mengirim "$command"...');
    try {
      return await _elmController.sendCommand(command);
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _setBusy(false);
    }
  }

  void clearLogs() {
    _elmController.clearLogs();
    notifyListeners();
  }

  String buildPlainTextLogs() {
    if (_elmController.logs.isEmpty) {
      return 'Belum ada log komunikasi ELM327.';
    }
    return _elmController.logs.map((e) => e.formattedLine).join('\n');
  }

  /// Menghasilkan template laporan Field Testing sesuai Section 6 blueprint.
  String buildFieldReportTemplate() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final rawLines = _elmController.logs
        .where((e) => e.direction == LogDirection.tx || e.direction == LogDirection.rx)
        .map((e) => '${e.direction.prefix} ${e.message}')
        .join('\n');

    return '''### LAPORAN FIELD TESTING - $dateStr
- **Mobil:** [Isi Merek, Model, Tahun]
- **Adapter ELM327:** ${_adapterVersion ?? 'ELM327 v1.5 HS/MS Switch'}
- **Posisi Saklar:** ${_activeBus.label}
- **Preset Merek:** ${_selectedBrand.label}

#### 1. Raw Log dari Terminal Aplikasi:
$rawLines

#### 2. Masalah yang Ditemukan:
- [ ] Gagal konek Bluetooth / Putus-putus
- [ ] Respons `NO DATA` atau `CAN ERROR`
- [ ] Respons diterima (ada hex), tapi aplikasi gagal mem-parsing kode DTC
- [ ] Kode terbaca, tapi deskripsi tidak sesuai / tidak ada di kamus
''';
  }

  Future<String> exportLogsToTxt() async {
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File('${dir.path}/forlims_obd_log_$ts.txt');
    await file.writeAsString(buildFieldReportTemplate());

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'ForLims OBD-II Raw Terminal Log',
      ),
    );
    return file.path;
  }

  @override
  void dispose() {
    _isLivePolling = false;
    _connStateSub?.cancel();
    _logSub?.cancel();
    _elmController.dispose();
    _connection.dispose();
    super.dispose();
  }
}
