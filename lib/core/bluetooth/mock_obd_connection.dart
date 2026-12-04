import 'dart:async';

import 'obd_connection.dart';

/// Adapter ELM327 v1.5 virtual untuk pengujian alur diagnostik tanpa mobil fisik.
class MockObdConnection implements ObdConnectionInterface {
  final StreamController<ObdConnectionState> _stateController =
      StreamController<ObdConnectionState>.broadcast();
  final StreamController<String> _dataController =
      StreamController<String>.broadcast();

  ObdConnectionState _state = ObdConnectionState.disconnected;
  ObdDevice? _connectedDevice;
  String _protocol = '6';
  String _txHeader = '7DF';
  bool _engineCleared = false;
  bool _absCleared = false;
  bool _bcmCleared = false;
  bool _spacesOff = true;

  static const ObdDevice virtualDevice = ObdDevice(
    name: 'ELM327 v1.5 Simulator (HS/MS-CAN)',
    address: 'SIM:ELM327:15',
    isBonded: true,
  );

  @override
  String get transportName => 'Simulator ELM327 Virtual';

  @override
  ObdConnectionState get state => _state;

  @override
  Stream<ObdConnectionState> get stateStream => _stateController.stream;

  @override
  Stream<String> get dataStream => _dataController.stream;

  @override
  ObdDevice? get connectedDevice => _connectedDevice;

  @override
  Future<bool> ensurePermissions() async => true;

  @override
  Future<List<ObdDevice>> getPairedDevices() async => const [virtualDevice];

  @override
  Future<void> connect(ObdDevice device) async {
    _state = ObdConnectionState.connecting;
    _stateController.add(_state);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _connectedDevice = device;
    _state = ObdConnectionState.connected;
    _stateController.add(_state);
  }

  @override
  Future<void> disconnect() async {
    _connectedDevice = null;
    _state = ObdConnectionState.disconnected;
    _stateController.add(_state);
  }

  @override
  Future<void> write(String data) async {
    if (_state != ObdConnectionState.connected) {
      throw StateError('Simulator belum terhubung.');
    }

    final command = data.replaceAll('\r', '').replaceAll('\n', '').trim().toUpperCase();
    final response = _buildResponse(command);

    // Simulasikan respons bertahap seperti serial RFCOMM ELM327.
    Future<void>.delayed(const Duration(milliseconds: 35), () {
      if (!_dataController.isClosed && _state == ObdConnectionState.connected) {
        _dataController.add(response);
      }
    });
  }

  String _formatFrame(String rawWithSpaces) {
    if (!_spacesOff) return rawWithSpaces;
    final parts = rawWithSpaces.split(' ');
    if (parts.length <= 1) return rawWithSpaces;
    return parts.join('');
  }

  String _buildResponse(String cmd) {
    if (cmd == 'AT Z' || cmd == 'ATZ') {
      _protocol = '6';
      _txHeader = '7DF';
      _spacesOff = false;
      return 'ELM327 v1.5\r\r>';
    }
    if (cmd == 'AT S0' || cmd == 'ATS0') {
      _spacesOff = true;
      return 'OK\r\r>';
    }
    if (cmd == 'AT S1' || cmd == 'ATS1') {
      _spacesOff = false;
      return 'OK\r\r>';
    }
    if (cmd == 'AT E0' ||
        cmd == 'ATE0' ||
        cmd == 'AT L0' ||
        cmd == 'ATL0' ||
        cmd == 'AT H1' ||
        cmd == 'ATH1' ||
        cmd == 'AT CAF1' ||
        cmd == 'ATCAF1' ||
        cmd == 'AT CFC1' ||
        cmd == 'ATCFC1' ||
        cmd == 'AT AT1' ||
        cmd == 'ATAT1' ||
        cmd == 'AT AT2' ||
        cmd == 'ATAT2' ||
        cmd.startsWith('AT CRA') ||
        cmd.startsWith('ATCRA')) {
      return 'OK\r\r>';
    }
    if (cmd.startsWith('AT SP ') || cmd.startsWith('ATSP')) {
      _protocol = cmd.substring(cmd.length - 1);
      return 'OK\r\r>';
    }
    if (cmd.startsWith('AT SH ') || cmd.startsWith('ATSH')) {
      _txHeader = cmd.replaceFirst(RegExp(r'^AT\s*SH\s*'), '').trim();
      return 'OK\r\r>';
    }

    if (cmd == '03') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      if (_engineCleared) {
        return '${_formatFrame('7E8 02 43 00')}\r\r>';
      }
      return '${_formatFrame('7E8 06 43 02 01 71 03 00')}\r\r>';
    }
    if (cmd == '07') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 02 47 00')}\r\r>';
    }
    if (cmd == '04') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      _engineCleared = true;
      return '${_formatFrame('7E8 01 44')}\r\r>';
    }

    if (cmd == '19 02 FF' || cmd == '19 02 8F' || cmd == '19 02 09') {
      if (_txHeader == '760' && _protocol == '6') {
        if (_absCleared) {
          return '${_formatFrame('768 03 59 02 FF')}\r\r>';
        }
        // Contoh persis dari Section 6 blueprint (C0031 + U3000:49 multi-frame).
        return '${_formatFrame('768 10 0B 59 02 FF 40 31 00')}\r'
            '${_formatFrame('768 21 09 F0 00 49 09')}\r\r>';
      }
      if (_txHeader == '726' && _protocol == 'B') {
        if (_bcmCleared) {
          return '${_formatFrame('72E 03 59 02 FF')}\r\r>';
        }
        return '${_formatFrame('72E 07 59 02 FF F0 00 49 09')}\r\r>';
      }
      return 'NO DATA\r\r>';
    }

    if (cmd == 'AT RV' || cmd == 'ATRV') {
      return '12.7V\r\r>';
    }

    if (cmd == '01 05' || cmd == '0105') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 03 41 05 80')}\r\r>'; // 88 C
    }
    if (cmd == '22 F4 05' || cmd == '22F405') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 04 62 F4 05 80')}\r\r>';
    }
    if (cmd == '01 5C' || cmd == '015C') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 03 41 5C 86')}\r\r>'; // 94 C
    }
    if (cmd == '22 F4 5C' || cmd == '22F45C') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 04 62 F4 5C 86')}\r\r>';
    }
    if (cmd == '01 0C' || cmd == '010C') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 04 41 0C 0C D0')}\r\r>'; // 820 RPM
    }
    if (cmd == '01 0D' || cmd == '010D') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 03 41 0D 20')}\r\r>'; // 32 km/h
    }
    if (cmd == '01 11' || cmd == '0111') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 03 41 11 26')}\r\r>'; // ~14.9%
    }
    if (cmd == '22 F4 11' || cmd == '22F411') {
      if (_protocol != '6') return 'NO DATA\r\r>';
      return '${_formatFrame('7E8 04 62 F4 11 26')}\r\r>';
    }
    if (cmd == '10 03' || cmd == '1003') {
      if (_txHeader == '7E0' && _protocol == '6') {
        return '${_formatFrame('7E8 02 50 03')}\r\r>';
      }
      return 'NO DATA\r\r>';
    }
    if (cmd == '11 01' || cmd == '1101') {
      if (_txHeader == '7E0' && _protocol == '6') {
        return '${_formatFrame('7E8 02 51 01')}\r\r>';
      }
      return 'NO DATA\r\r>';
    }
    if (cmd == '11 03' || cmd == '1103') {
      if (_txHeader == '7E0' && _protocol == '6') {
        return '${_formatFrame('7E8 02 51 03')}\r\r>';
      }
      return 'NO DATA\r\r>';
    }

    // Simulasi 4 sensor kecepatan roda ABS (760): FL (22 2B 06) drop ke 0 km/h sesuai C0031.
    if (_txHeader == '760' && _protocol == '6') {
      if (cmd == '22 2B 06' || cmd == '222B06') {
        return '${_formatFrame('768 04 62 2B 06 00')}\r\r>';
      }
      if (cmd == '22 2B 07' || cmd == '222B07') {
        return '${_formatFrame('768 04 62 2B 07 20')}\r\r>';
      }
      if (cmd == '22 2B 08' || cmd == '222B08') {
        return '${_formatFrame('768 04 62 2B 08 20')}\r\r>';
      }
      if (cmd == '22 2B 09' || cmd == '222B09') {
        return '${_formatFrame('768 04 62 2B 09 20')}\r\r>';
      }
    }

    if (cmd == '14 FF FF FF') {
      if (_txHeader == '7E0' && _protocol == '6') {
        _engineCleared = true;
        return '${_formatFrame('7E8 01 54')}\r\r>';
      }
      if (_txHeader == '760' && _protocol == '6') {
        _absCleared = true;
        return '${_formatFrame('768 01 54')}\r\r>';
      }
      if (_txHeader == '726' && _protocol == 'B') {
        _bcmCleared = true;
        return '${_formatFrame('72E 01 54')}\r\r>';
      }
      return 'NO DATA\r\r>';
    }

    return '?\r\r>';
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
    await _dataController.close();
  }
}
