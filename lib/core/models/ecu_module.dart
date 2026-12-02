/// Jenis jalur CAN pada adapter ELM327 dengan saklar fisik HS/MS-CAN.
enum CanBusType {
  hsCan(
    label: 'HS-CAN',
    baudrateLabel: '500 kbps (Pin 6 & 14)',
    protocolCommand: 'AT SP 6',
  ),
  msCan(
    label: 'MS-CAN',
    baudrateLabel: '125 kbps (Pin 3 & 11)',
    protocolCommand: 'AT SP B',
  ),
  kwpFast(
    label: 'KWP2000',
    baudrateLabel: 'K-Line Fast Init (Pin 7)',
    protocolCommand: 'AT SP 5',
  );

  const CanBusType({
    required this.label,
    required this.baudrateLabel,
    required this.protocolCommand,
  });

  final String label;
  final String baudrateLabel;
  final String protocolCommand;
}

/// Protokol diagnostik yang digunakan untuk membaca dan menghapus DTC modul.
enum DiagnosticProtocol {
  obd2(label: 'Standard OBD-II'),
  uds(label: 'UDS (ISO 14229)');

  const DiagnosticProtocol({required this.label});

  final String label;
}

/// Preset merek kendaraan untuk alamat CAN ID modul diagnostik.
enum VehicleBrandPreset {
  fordMazda('Ford / Mazda'),
  toyotaDaihatsu('Toyota / Daihatsu (Avanza, Calya, Sigra, Agya, Ayla, Xenia)'),
  honda('Honda'),
  mitsubishi('Mitsubishi');

  const VehicleBrandPreset(this.label);

  final String label;
}

/// Definisi modul ECU beserta alamat header TX/RX dan jalur CAN.
class EcuModule {
  const EcuModule({
    required this.id,
    required this.name,
    required this.shortName,
    required this.txHeader,
    required this.busType,
    required this.protocol,
    required this.brandPreset,
    this.rxHeader,
    this.useRxFilter = true,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final String shortName;
  final String txHeader;
  final String? rxHeader;
  final bool useRxFilter;
  final CanBusType busType;
  final DiagnosticProtocol protocol;
  final VehicleBrandPreset brandPreset;
  final bool isCustom;

  EcuModule copyWith({
    String? id,
    String? name,
    String? shortName,
    String? txHeader,
    String? rxHeader,
    bool clearRxHeader = false,
    bool? useRxFilter,
    CanBusType? busType,
    DiagnosticProtocol? protocol,
    VehicleBrandPreset? brandPreset,
    bool? isCustom,
  }) {
    return EcuModule(
      id: id ?? this.id,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      txHeader: txHeader ?? this.txHeader,
      rxHeader: clearRxHeader ? null : (rxHeader ?? this.rxHeader),
      useRxFilter: useRxFilter ?? this.useRxFilter,
      busType: busType ?? this.busType,
      protocol: protocol ?? this.protocol,
      brandPreset: brandPreset ?? this.brandPreset,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  /// Daftar preset bawaan berdasarkan merek kendaraan.
  static List<EcuModule> presetsForBrand(VehicleBrandPreset preset) {
    switch (preset) {
      case VehicleBrandPreset.fordMazda:
        return const [
          EcuModule(
            id: 'fm_engine_obd',
            name: 'Engine / PCM (OBD-II)',
            shortName: 'Engine',
            txHeader: '7DF',
            rxHeader: '7E8',
            useRxFilter: false,
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.obd2,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_engine_uds',
            name: 'Engine / PCM (UDS)',
            shortName: 'PCM UDS',
            txHeader: '7E0',
            rxHeader: '7E8',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_tcm',
            name: 'TCM / Transmisi',
            shortName: 'TCM',
            txHeader: '7E1',
            rxHeader: '7E9',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_abs',
            name: 'ABS / DSC Module',
            shortName: 'ABS',
            txHeader: '760',
            rxHeader: '768',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_eps',
            name: 'EPS / PSCM Steering',
            shortName: 'EPS',
            txHeader: '730',
            rxHeader: '738',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_bcm',
            name: 'BCM / Body Control',
            shortName: 'BCM',
            txHeader: '726',
            rxHeader: '72E',
            busType: CanBusType.msCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_ipc',
            name: 'IPC / Speedometer',
            shortName: 'IPC',
            txHeader: '720',
            rxHeader: '728',
            busType: CanBusType.msCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
          EcuModule(
            id: 'fm_acm',
            name: 'ACM / Audio Module',
            shortName: 'ACM',
            txHeader: '727',
            rxHeader: '72F',
            busType: CanBusType.msCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.fordMazda,
          ),
        ];
      case VehicleBrandPreset.toyotaDaihatsu:
        return const [
          EcuModule(
            id: 'td_engine_obd',
            name: 'Engine / EFI (OBD-II CAN)',
            shortName: 'Engine',
            txHeader: '7DF',
            rxHeader: '7E8',
            useRxFilter: false,
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.obd2,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_engine_uds',
            name: 'Engine / EFI (UDS / KWP)',
            shortName: 'EFI UDS',
            txHeader: '7E0',
            rxHeader: '7E8',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_tcm',
            name: 'A/T / CVT Transmisi',
            shortName: 'AT/CVT',
            txHeader: '7E1',
            rxHeader: '7E9',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_abs',
            name: 'ABS / VSC Module',
            shortName: 'ABS',
            txHeader: '7B0',
            rxHeader: '7B8',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_eps',
            name: 'EPS / Power Steering',
            shortName: 'EPS',
            txHeader: '7A1',
            rxHeader: '7A9',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_srs',
            name: 'SRS / Airbag',
            shortName: 'Airbag',
            txHeader: '780',
            rxHeader: '788',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_ipc',
            name: 'Combination Meter / Speedo',
            shortName: 'Meter',
            txHeader: '7C0',
            rxHeader: '7C8',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
          EcuModule(
            id: 'td_engine_kwp',
            name: 'Engine / EFI (KWP2000 K-Line)',
            shortName: 'Engine KWP',
            txHeader: '7DF',
            useRxFilter: false,
            busType: CanBusType.kwpFast,
            protocol: DiagnosticProtocol.obd2,
            brandPreset: VehicleBrandPreset.toyotaDaihatsu,
          ),
        ];
      case VehicleBrandPreset.honda:
        return const [
          EcuModule(
            id: 'hn_engine_obd',
            name: 'Engine / PGM-FI (OBD-II)',
            shortName: 'Engine',
            txHeader: '7DF',
            rxHeader: '7E8',
            useRxFilter: false,
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.obd2,
            brandPreset: VehicleBrandPreset.honda,
          ),
          EcuModule(
            id: 'hn_abs',
            name: 'ABS / VSA Modulator',
            shortName: 'ABS',
            txHeader: '7B0',
            rxHeader: '7B8',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.honda,
          ),
        ];
      case VehicleBrandPreset.mitsubishi:
        return const [
          EcuModule(
            id: 'mt_engine_obd',
            name: 'Engine / MPI (OBD-II)',
            shortName: 'Engine',
            txHeader: '7DF',
            rxHeader: '7E8',
            useRxFilter: false,
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.obd2,
            brandPreset: VehicleBrandPreset.mitsubishi,
          ),
          EcuModule(
            id: 'mt_abs',
            name: 'ABS / ASC Module',
            shortName: 'ABS',
            txHeader: '784',
            rxHeader: '78C',
            busType: CanBusType.hsCan,
            protocol: DiagnosticProtocol.uds,
            brandPreset: VehicleBrandPreset.mitsubishi,
          ),
        ];
    }
  }
}
