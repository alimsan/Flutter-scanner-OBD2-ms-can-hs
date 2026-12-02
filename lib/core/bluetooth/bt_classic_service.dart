import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_blue_classic/flutter_blue_classic.dart';
import 'package:permission_handler/permission_handler.dart';

import 'obd_connection.dart';

/// Implementasi koneksi Bluetooth Classic (SPP / RFCOMM) untuk adapter ELM327 HS/MS-CAN.
class BtClassicService implements ObdConnectionInterface {
  BtClassicService({FlutterBlueClassic? plugin})
      : _plugin = plugin ?? FlutterBlueClassic(usesFineLocation: false);

  final FlutterBlueClassic _plugin;
  final StreamController<ObdConnectionState> _stateController =
      StreamController<ObdConnectionState>.broadcast();
  final StreamController<String> _dataController =
      StreamController<String>.broadcast();

  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _inputSubscription;
  ObdConnectionState _state = ObdConnectionState.disconnected;
  ObdDevice? _connectedDevice;
  bool _disposed = false;

  @override
  String get transportName => 'Bluetooth Classic (SPP)';

  @override
  ObdConnectionState get state => _state;

  @override
  Stream<ObdConnectionState> get stateStream => _stateController.stream;

  @override
  Stream<String> get dataStream => _dataController.stream;

  @override
  ObdDevice? get connectedDevice => _connectedDevice;

  void _setState(ObdConnectionState newState) {
    _state = newState;
    if (!_stateController.isClosed) {
      _stateController.add(newState);
    }
  }

  @override
  Future<bool> ensurePermissions() async {
    if (!Platform.isAndroid) {
      return false;
    }

    final statuses = await <Permission>[
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.locationWhenInUse,
    ].request();

    final connectGranted =
        statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    final scanGranted = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    final locationGranted =
        statuses[Permission.locationWhenInUse]?.isGranted ?? false;

    // Android 12+ memakai BLUETOOTH_CONNECT & BLUETOOTH_SCAN.
    // Android <= 11 mengandalkan permission lokasi untuk discovery.
    return (connectGranted && scanGranted) || locationGranted;
  }

  @override
  Future<List<ObdDevice>> getPairedDevices() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Bluetooth Classic SPP hanya didukung di Android. '
        'Untuk iOS gunakan adapter BLE dengan transport BLE.',
      );
    }

    final permitted = await ensurePermissions();
    if (!permitted) {
      throw StateError(
        'Izin Bluetooth belum diberikan. Aktifkan izin Nearby Devices / Bluetooth.',
      );
    }

    final isEnabled = await _plugin.isEnabled;
    if (!isEnabled) {
      final turnedOn = await _plugin.turnOn();
      if (!turnedOn) {
        throw StateError('Bluetooth pada perangkat masih nonaktif.');
      }
    }

    final bonded = await _plugin.bondedDevices ?? <BluetoothDevice>[];
    return bonded
        .map(
          (device) => ObdDevice(
            name: (device.alias?.trim().isNotEmpty ?? false)
                ? device.alias!.trim()
                : ((device.name?.trim().isNotEmpty ?? false)
                    ? device.name!.trim()
                    : device.address),
            address: device.address,
            isBonded: device.bondState == BluetoothBondState.bonded,
          ),
        )
        .toList();
  }

  @override
  Future<void> connect(ObdDevice device) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Bluetooth Classic SPP hanya didukung di Android.',
      );
    }

    await disconnect();
    _setState(ObdConnectionState.connecting);

    try {
      final connection = await _plugin.connect(device.address);
      if (connection == null || !connection.isConnected) {
        throw StateError('Gagal membuka soket SPP ke ${device.name}.');
      }

      _connection = connection;
      _connectedDevice = device;

      _inputSubscription = connection.input?.listen(
        (Uint8List bytes) {
          if (bytes.isEmpty || _dataController.isClosed) return;
          _dataController.add(ascii.decode(bytes, allowInvalid: true));
        },
        onError: (_) {
          _handleRemoteDisconnect();
        },
        onDone: _handleRemoteDisconnect,
        cancelOnError: true,
      );

      _setState(ObdConnectionState.connected);
    } catch (e) {
      await _cleanupConnection();
      _setState(ObdConnectionState.disconnected);
      rethrow;
    }
  }

  void _handleRemoteDisconnect() {
    if (_disposed) return;
    _cleanupConnection();
    _setState(ObdConnectionState.disconnected);
  }

  Future<void> _cleanupConnection() async {
    await _inputSubscription?.cancel();
    _inputSubscription = null;

    final conn = _connection;
    _connection = null;
    _connectedDevice = null;
    if (conn != null) {
      try {
        await conn.close();
      } catch (_) {}
    }
  }

  @override
  Future<void> disconnect() async {
    await _cleanupConnection();
    _setState(ObdConnectionState.disconnected);
  }

  @override
  Future<void> write(String data) async {
    final conn = _connection;
    if (conn == null || !conn.isConnected || _state != ObdConnectionState.connected) {
      throw StateError('Adapter ELM327 belum terhubung.');
    }
    conn.output.add(Uint8List.fromList(ascii.encode(data)));
    await conn.output.allSent;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _cleanupConnection();
    await _stateController.close();
    await _dataController.close();
  }
}
