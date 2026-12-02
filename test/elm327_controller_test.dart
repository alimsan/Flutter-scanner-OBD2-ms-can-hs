import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forlims_obd/core/bluetooth/mock_obd_connection.dart';
import 'package:forlims_obd/core/bluetooth/obd_connection.dart';
import 'package:forlims_obd/core/models/ecu_module.dart';
import 'package:forlims_obd/core/protocol/elm327_controller.dart';

class _ScriptedObdConnection implements ObdConnectionInterface {
  _ScriptedObdConnection(this._responder);

  final String Function(String cmd) _responder;
  final List<String> sentCommands = [];
  final StreamController<ObdConnectionState> _stateController =
      StreamController<ObdConnectionState>.broadcast();
  final StreamController<String> _dataController =
      StreamController<String>.broadcast();
  ObdConnectionState _state = ObdConnectionState.connected;

  @override
  String get transportName => 'Scripted Test';

  @override
  ObdConnectionState get state => _state;

  @override
  Stream<ObdConnectionState> get stateStream => _stateController.stream;

  @override
  Stream<String> get dataStream => _dataController.stream;

  @override
  ObdDevice? get connectedDevice =>
      const ObdDevice(name: 'Test', address: '00:00:00:00:00:00');

  @override
  Future<bool> ensurePermissions() async => true;

  @override
  Future<List<ObdDevice>> getPairedDevices() async => const [];

  @override
  Future<void> connect(ObdDevice device) async {
    _state = ObdConnectionState.connected;
  }

  @override
  Future<void> disconnect() async {
    _state = ObdConnectionState.disconnected;
  }

  @override
  Future<void> write(String data) async {
    final cmd = data.replaceAll('\r', '').trim();
    sentCommands.add(cmd);
    final reply = _responder(cmd);
    Future<void>.microtask(() => _dataController.add(reply));
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
    await _dataController.close();
  }
}

void main() {
  group('Elm327Controller', () {
    test('menjalankan urutan handshake AT Z..AT CFC1 dengan benar', () async {
      final conn = _ScriptedObdConnection((cmd) {
        if (cmd == 'AT Z') return 'ELM327 v1.5\r\r>';
        return 'OK\r\r>';
      });
      final elm = Elm327Controller(conn);

      final version = await elm.initializeAdapter();

      expect(version, 'ELM327 v1.5');
      expect(conn.sentCommands, [
        'AT Z',
        'AT E0',
        'AT L0',
        'AT S0',
        'AT H1',
        'AT CAF1',
        'AT CFC1',
      ]);

      await elm.dispose();
      await conn.dispose();
    });

    test('melakukan fallback otomatis dari 19 02 FF ke 19 02 8F saat NRC 12', () async {
      final conn = _ScriptedObdConnection((cmd) {
        if (cmd == '19 02 FF') return '768 03 7F 19 12\r\r>';
        if (cmd == '19 02 8F') {
          return '768 10 0B 59 02 8F 40 31 00\r768 21 09 F0 00 49 09\r\r>';
        }
        return 'OK\r\r>';
      });
      final elm = Elm327Controller(conn);
      final absModule = EcuModule.presetsForBrand(VehicleBrandPreset.fordMazda)
          .firstWhere((m) => m.shortName == 'ABS');

      final outcome = await elm.scanModule(absModule);

      expect(outcome.succeeded, isTrue);
      expect(outcome.dtcs.map((d) => d.displayCode), ['C0031', 'U3000:49']);
      expect(conn.sentCommands, containsAllInOrder([
        'AT SH 760',
        'AT CRA 768',
        '19 02 FF',
        '19 02 8F',
        'AT CRA',
      ]));

      await elm.dispose();
      await conn.dispose();
    });

    test('end-to-end dengan MockObdConnection untuk Engine dan ABS', () async {
      final mock = MockObdConnection();
      await mock.connect(MockObdConnection.virtualDevice);
      final elm = Elm327Controller(mock);

      final version = await elm.initializeAdapter();
      await elm.selectCanBus(CanBusType.hsCan);
      expect(version, 'ELM327 v1.5');

      final presets = EcuModule.presetsForBrand(VehicleBrandPreset.fordMazda);
      final engineOutcome = await elm.scanModule(presets.first);
      expect(engineOutcome.succeeded, isTrue);
      expect(engineOutcome.dtcs.map((d) => d.code), ['P0171', 'P0300']);

      final absModule = presets.firstWhere((m) => m.shortName == 'ABS');
      final absOutcome = await elm.scanModule(absModule);
      expect(absOutcome.succeeded, isTrue);
      expect(absOutcome.dtcs.map((d) => d.displayCode), ['C0031', 'U3000:49']);

      await elm.dispose();
      await mock.dispose();
    });

    test('fallback Toyota/Daihatsu ABS 7B0 ke KWP2000 18 00 FF 00 dan Clear 14 FF 00', () async {
      final conn = _ScriptedObdConnection((cmd) {
        if (cmd == '19 02 FF' || cmd == '19 02 8F' || cmd == '19 02 09') {
          return '7B8 03 7F 19 11\r\r>';
        }
        if (cmd == '18 00 FF 00') {
          return '7B8 05 58 01 42 05 09\r\r>';
        }
        if (cmd == '14 FF FF FF') {
          return '7B8 03 7F 14 13\r\r>';
        }
        if (cmd == '14 FF 00') {
          return '7B8 01 54\r\r>';
        }
        return 'OK\r\r>';
      });
      final elm = Elm327Controller(conn);
      final toyotaAbs =
          EcuModule.presetsForBrand(VehicleBrandPreset.toyotaDaihatsu)
              .firstWhere((m) => m.shortName == 'ABS');

      final outcome = await elm.scanModule(toyotaAbs);
      expect(outcome.succeeded, isTrue);
      expect(outcome.dtcs.map((d) => d.code), ['C0205']);

      final clearResp = await elm.clearModuleDtcs(toyotaAbs);
      expect(clearResp, contains('54'));
      expect(conn.sentCommands, containsAllInOrder([
        'AT SH 7B0',
        'AT CRA 7B8',
        '14 FF FF FF',
        '14 FF 00',
        'AT CRA',
      ]));

      await elm.dispose();
      await conn.dispose();
    });

    test('resetPcmForThrottleRelearn menjalankan UDS 14/10 03/11 01 dan fallback ke 11 03', () async {
      final connHard = _ScriptedObdConnection((cmd) {
        if (cmd == '14 FF FF FF') return '7E8 01 54\r\r>';
        if (cmd == '10 03') return '7E8 02 50 03\r\r>';
        if (cmd == '11 01') return '7E8 02 51 01\r\r>';
        return 'OK\r\r>';
      });
      final elmHard = Elm327Controller(connHard);
      final hardResult = await elmHard.resetPcmForThrottleRelearn();
      expect(hardResult.clearedAdaptations, isTrue);
      expect(hardResult.extendedSessionOpened, isTrue);
      expect(hardResult.ecuResetSucceeded, isTrue);
      expect(hardResult.resetMethod, contains('11 01'));
      await elmHard.dispose();
      await connHard.dispose();

      final connSoft = _ScriptedObdConnection((cmd) {
        if (cmd == '14 FF FF FF') return '7E8 01 54\r\r>';
        if (cmd == '10 03') return '7E8 02 50 03\r\r>';
        if (cmd == '11 01') return '7E8 03 7F 11 12\r\r>';
        if (cmd == '11 03') return '7E8 02 51 03\r\r>';
        return 'OK\r\r>';
      });
      final elmSoft = Elm327Controller(connSoft);
      final softResult = await elmSoft.resetPcmForThrottleRelearn();
      expect(softResult.ecuResetSucceeded, isTrue);
      expect(softResult.resetMethod, contains('11 03'));
      expect(connSoft.sentCommands, containsAllInOrder(['11 01', '11 03']));
      await elmSoft.dispose();
      await connSoft.dispose();
    });
  });
}
