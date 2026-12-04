import 'ecu_module.dart';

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

/// Rumus konversi payload hex dari respons OBD-II (`41`), KWP (`61`), atau UDS (`62`).
enum LiveFormulaType {
  tempOffset40,
  rpm,
  speedByte,
  percentByte,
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
    this.wheelSlotIndex,
    this.warnHigh,
    this.isSlowChanging = false,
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
  final int? wheelSlotIndex;
  final double? warnHigh;
  final bool isSlowChanging;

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
    int? wheelSlotIndex,
    double? warnHigh,
    bool? isSlowChanging,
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
      wheelSlotIndex: wheelSlotIndex ?? this.wheelSlotIndex,
      warnHigh: warnHigh ?? this.warnHigh,
      isSlowChanging: isSlowChanging ?? this.isSlowChanging,
    );
  }

  /// Preset default (Ford/Mazda).
  static List<LiveSensorSpec> defaultSpecs() =>
      specsForBrand(VehicleBrandPreset.fordMazda);

  /// Preset sensor Mesin & 4 Sensor Roda ABS menyesuaikan merek kendaraan.
  static List<LiveSensorSpec> specsForBrand(VehicleBrandPreset preset) {
    final isToyotaDaihatsu = preset == VehicleBrandPreset.toyotaDaihatsu;
    final presets = EcuModule.presetsForBrand(preset);
    final absModule = presets.firstWhere(
      (m) => m.shortName.toUpperCase().contains('ABS'),
      orElse: () => presets.first,
    );

    final engineSpecs = <LiveSensorSpec>[
      const LiveSensorSpec(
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
        isSlowChanging: true,
      ),
      LiveSensorSpec(
        id: 'oit',
        name: 'OIT / EOT (Suhu Oli Mesin)',
        shortName: 'OIT',
        unit: '°C',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: isToyotaDaihatsu
            ? const ['01 5C', '21 82', '22 F4 5C']
            : const ['01 5C', '22 03 F3', '22 05 4A', '22 11 54', '22 F4 5C', '22 13 10'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.tempOffset40,
        warnHigh: 120,
        isSlowChanging: true,
      ),
      const LiveSensorSpec(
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
      const LiveSensorSpec(
        id: 'tps',
        name: 'TPS (Posisi Throttle)',
        shortName: 'TPS',
        unit: '%',
        txHeader: '7E0',
        rxHeader: '7E8',
        commands: ['01 11', '22 F4 11'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.percentByte,
      ),
      const LiveSensorSpec(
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
      const LiveSensorSpec(
        id: 'batt',
        name: 'Tegangan Aki (Adapter)',
        shortName: 'Aki',
        unit: 'V',
        txHeader: 'AT',
        rxHeader: null,
        commands: ['AT RV'],
        category: LiveSensorCategory.engine,
        formula: LiveFormulaType.voltage,
        isSlowChanging: true,
      ),
    ];

    if (isToyotaDaihatsu) {
      return [
        ...engineSpecs,
        LiveSensorSpec(
          id: 'ws_fl',
          name: 'Roda Depan Kiri (FL)',
          shortName: 'FL',
          unit: 'km/h',
          txHeader: absModule.txHeader,
          rxHeader: absModule.rxHeader,
          commands: const ['21 03', '21 01'],
          category: LiveSensorCategory.wheels,
          formula: LiveFormulaType.wheelSpeedUds,
          wheelPosition: 'FL',
          wheelSlotIndex: 0,
        ),
        LiveSensorSpec(
          id: 'ws_fr',
          name: 'Roda Depan Kanan (FR)',
          shortName: 'FR',
          unit: 'km/h',
          txHeader: absModule.txHeader,
          rxHeader: absModule.rxHeader,
          commands: const ['21 03', '21 01'],
          category: LiveSensorCategory.wheels,
          formula: LiveFormulaType.wheelSpeedUds,
          wheelPosition: 'FR',
          wheelSlotIndex: 1,
        ),
        LiveSensorSpec(
          id: 'ws_rl',
          name: 'Roda Belakang Kiri (RL)',
          shortName: 'RL',
          unit: 'km/h',
          txHeader: absModule.txHeader,
          rxHeader: absModule.rxHeader,
          commands: const ['21 03', '21 01'],
          category: LiveSensorCategory.wheels,
          formula: LiveFormulaType.wheelSpeedUds,
          wheelPosition: 'RL',
          wheelSlotIndex: 2,
        ),
        LiveSensorSpec(
          id: 'ws_rr',
          name: 'Roda Belakang Kanan (RR)',
          shortName: 'RR',
          unit: 'km/h',
          txHeader: absModule.txHeader,
          rxHeader: absModule.rxHeader,
          commands: const ['21 03', '21 01'],
          category: LiveSensorCategory.wheels,
          formula: LiveFormulaType.wheelSpeedUds,
          wheelPosition: 'RR',
          wheelSlotIndex: 3,
        ),
      ];
    }

    return [
      ...engineSpecs,
      LiveSensorSpec(
        id: 'ws_fl',
        name: 'Depan Kiri (FL)',
        shortName: 'FL',
        unit: 'km/h',
        txHeader: absModule.txHeader,
        rxHeader: absModule.rxHeader,
        commands: const ['22 2B 06', '22 2B 00'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'FL',
      ),
      LiveSensorSpec(
        id: 'ws_fr',
        name: 'Depan Kanan (FR)',
        shortName: 'FR',
        unit: 'km/h',
        txHeader: absModule.txHeader,
        rxHeader: absModule.rxHeader,
        commands: const ['22 2B 07', '22 2B 01'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'FR',
      ),
      LiveSensorSpec(
        id: 'ws_rl',
        name: 'Belakang Kiri (RL)',
        shortName: 'RL',
        unit: 'km/h',
        txHeader: absModule.txHeader,
        rxHeader: absModule.rxHeader,
        commands: const ['22 2B 08', '22 2B 02'],
        category: LiveSensorCategory.wheels,
        formula: LiveFormulaType.wheelSpeedUds,
        wheelPosition: 'RL',
      ),
      LiveSensorSpec(
        id: 'ws_rr',
        name: 'Belakang Kanan (RR)',
        shortName: 'RR',
        unit: 'km/h',
        txHeader: absModule.txHeader,
        rxHeader: absModule.rxHeader,
        commands: const ['22 2B 09', '22 2B 03'],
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
        spec.formula == LiveFormulaType.wheelSpeedUds ||
        spec.formula == LiveFormulaType.percentByte) {
      return v.toStringAsFixed(1);
    }
    return v.round().toString();
  }

  bool get isWarningHigh =>
      value != null && spec.warnHigh != null && value! >= spec.warnHigh!;
}
