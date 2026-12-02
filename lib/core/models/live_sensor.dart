/// Kategori sensor realtime di layar Live Data.
enum LiveSensorCategory {
  engine,
  wheels,
}

/// Filter tampilan di layar Live Data.
enum LiveSensorFilter {
  all,
  engine,
  wheels,
}

/// Rumus konversi payload hex dari respons OBD-II (`41`) atau UDS (`62`).
enum LiveFormulaType {
  tempOffset40,
  rpm,
  speedByte,
  wheelSpeedUds,
  voltage,
}

/// Definisi satu parameter sensor realtime beserta header CAN dan daftar PID fallback.
class LiveSensorSpec {
  const LiveSensorSpec({
    required this.id,
    required this.name,
    required this.shortName,
    required this.unit,
    required this.txHeader,
    required this.commands,
    required this.category,
    required this.formula,
    this.rxHeader,
    this.wheelPosition,
    this.warnHigh,
  });

  final String id;
  final String name;
  final String shortName;
  final String unit;
  final String txHeader;
  final String? rxHeader;
  final List<String> commands;
  final LiveSensorCategory category;
  final LiveFormulaType formula;
  final String? wheelPosition;
  final double? warnHigh;

  LiveSensorSpec copyWith({
    String? id,
    String? name,
    String? shortName,
    String? unit,
    String? txHeader,
    String? rxHeader,
    bool clearRxHeader = false,
    List<String>? commands,
    LiveSensorCategory? category,
    LiveFormulaType? formula,
    String? wheelPosition,
    double? warnHigh,
  }) {
    return LiveSensorSpec(
      id: id ?? this.id,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      unit: unit ?? this.unit,
      txHeader: txHeader ?? this.txHeader,
      rxHeader: clearRxHeader ? null : (rxHeader ?? this.rxHeader),
      commands: commands ?? this.commands,
      category: category ?? this.category,
      formula: formula ?? this.formula,
      wheelPosition: wheelPosition ?? this.wheelPosition,
      warnHigh: warnHigh ?? this.warnHigh,
    );
  }

  /// Preset sensor Mesin (ECT, OIT/EOT, RPM, VSS, Aki) dan 4 Sensor Roda ABS (`760`).
  static List<LiveSensorSpec> defaultSpecs() {
    return const [
      LiveSensorSpec(
        id: 'ect',
        name: 'ECT (Suhu Coolant Mesin)',
        shortName: 'ECT',
        unit: '°C',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: ['01 05', '22 F4 05'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.tempOffset40,
        warnHigh: 105,
      ),
      LiveSensorSpec(
        id: 'oit',
        name: 'OIT / EOT (Suhu Oli Mesin)',
        shortName: 'OIT',
        unit: '°C',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: ['01 5C', '22 F4 5C', '22 13 10'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.tempOffset40,
        warnHigh: 120,
      ),
      LiveSensorSpec(
        id: 'rpm',
        name: 'Putaran Mesin (RPM)',
        shortName: 'RPM',
        unit: 'RPM',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: ['01 0C'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.rpm,
      ),
      LiveSensorSpec(
        id: 'vss',
        name: 'Kecepatan Kendaraan (VSS)',
        shortName: 'VSS',
        unit: 'km/h',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: ['01 0D'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.speedByte,
      ),
      LiveSensorSpec(
        id: 'batt',
        name: 'Tegangan Aki (Adapter)',
        shortName: 'Aki',
        unit: 'V',
        txHeader: 'AT',
        rxHeader: null,
        commands: ['AT RV'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.voltage,
      ),
      LiveSensorSpec(
        id: 'ws_fl',
        name: 'Roda Depan Kiri (FL)',
        shortName: 'FL',
        unit: 'km/h',
        txHeader: '760',
        rxHeader: '768',
        commands: ['22 2B 07', '22 2B 00'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'FL',
      ),
      LiveSensorSpec(
        id: 'ws_fr',
        name: 'Roda Depan Kanan (FR)',
        shortName: 'FR',
        unit: 'km/h',
        txHeader: '760',
        rxHeader: '768',
        commands: ['22 2B 06', '22 2B 01'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'FR',
      ),
      LiveSensorSpec(
        id: 'ws_rl',
        name: 'Roda Belakang Kiri (RL)',
        shortName: 'RL',
        unit: 'km/h',
        txHeader: '760',
        rxHeader: '768',
        commands: ['22 2B 09', '22 2B 02'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'RL',
      ),
      LiveSensorSpec(
        id: 'ws_rr',
        name: 'Roda Belakang Kanan (RR)',
        shortName: 'RR',
        unit: 'km/h',
        txHeader: '760',
        rxHeader: '768',
        commands: ['22 2B 08', '22 2B 03'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'RR',
      ),
    ];
  }
}

/// Hasil pembacaan terakhir satu sensor Live Data.
class LiveSensorReading {
  const LiveSensorReading({
    required this.spec,
    required this.rawHex,
    required this.activeCommand,
    required this.updatedAt,
    required this.isSupported,
    this.value,
    this.note,
  });

  final LiveSensorSpec spec;
  final double? value;
  final String rawHex;
  final String activeCommand;
  final DateTime updatedAt;
  final bool isSupported;
  final String? note;

  String get formattedValue {
    final v = value;
    if (v == null) return '--';
    if (spec.formula == LiveFormulaType.rpm) {
      return v.round().toString();
    }
    if (spec.formula == LiveFormulaType.voltage ||
        spec.formula == LiveFormulaType.wheelSpeedUds) {
      return v.toStringAsFixed(1);
    }
    return v.round().toString();
  }

  bool get isWarningHigh =>
      value != null && spec.warnHigh != null && value! >= spec.warnHigh!;
}
