/// Representasi perangkat adapter OBD-II yang ditemukan atau sudah dipairing.
class ObdDevice {
  const ObdDevice({
    required this.name,
    required this.address,
    this.isBonded = false,
  });

  final String name;
  final String address;
  final bool isBonded;

  @override
  bool operator ==(Object other) {
    return other is ObdDevice && other.address == address;
  }

  @override
  int get hashCode => address.hashCode;
}

/// Status koneksi transport ke adapter ELM327.
enum ObdConnectionState {
  disconnected,
  connecting,
  connected,
}

/// Interface abstrak transport komunikasi OBD-II (Bluetooth Classic SPP, BLE, atau Simulator).
abstract class ObdConnectionInterface {
  String get transportName;

  ObdConnectionState get state;

  Stream<ObdConnectionState> get stateStream;

  Stream<String> get dataStream;

  ObdDevice? get connectedDevice;

  Future<bool> ensurePermissions();

  Future<List<ObdDevice>> getPairedDevices();

  Future<void> connect(ObdDevice device);

  Future<void> disconnect();

  Future<void> write(String data);

  Future<void> dispose();
}
