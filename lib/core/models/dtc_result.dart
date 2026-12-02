import 'ecu_module.dart';

/// Representasi bit status DTC pada UDS ISO 14229-1 (byte B4).
class DtcStatusFlags {
  const DtcStatusFlags({
    required this.rawByte,
    required this.testFailed,
    required this.testFailedThisCycle,
    required this.pending,
    required this.confirmed,
    required this.warningIndicator,
  });

  factory DtcStatusFlags.fromByte(int statusByte) {
    return DtcStatusFlags(
      rawByte: statusByte & 0xFF,
      testFailed: (statusByte & 0x01) != 0,
      testFailedThisCycle: (statusByte & 0x02) != 0,
      pending: (statusByte & 0x04) != 0,
      confirmed: (statusByte & 0x08) != 0,
      warningIndicator: (statusByte & 0x80) != 0,
    );
  }

  final int rawByte;
  final bool testFailed;
  final bool testFailedThisCycle;
  final bool pending;
  final bool confirmed;
  final bool warningIndicator;

  bool get isActive => testFailed || warningIndicator;

  String get rawHex =>
      rawByte.toRadixString(16).toUpperCase().padLeft(2, '0');

  List<String> get labels {
    final result = <String>[];
    if (warningIndicator) result.add('MIL / Lampu Nyala');
    if (testFailed) result.add('Aktif Saat Ini');
    if (confirmed) result.add('Tersimpan (Confirmed)');
    if (pending) result.add('Pending');
    if (result.isEmpty) {
      result.add('Histori (0x$rawHex)');
    }
    return result;
  }
}

/// Hasil pembacaan satu kode error (DTC) dari ECU.
class DtcResult {
  const DtcResult({
    required this.code,
    required this.description,
    required this.moduleName,
    required this.protocol,
    required this.rawHex,
    this.ftb,
    this.ftbDescription,
    this.statusByte,
    this.statusFlags,
    this.sourceCanId,
    this.obdStatusLabel,
  });

  final String code;
  final String? ftb;
  final String? ftbDescription;
  final int? statusByte;
  final DtcStatusFlags? statusFlags;
  final String description;
  final String moduleName;
  final String? sourceCanId;
  final DiagnosticProtocol protocol;
  final String rawHex;
  final String? obdStatusLabel;

  /// Format tampil: sertakan `:FTB` jika UDS memiliki Failure Type Byte selain `00`.
  String get displayCode {
    if (ftb != null && ftb!.isNotEmpty && ftb != '00') {
      return '$code:$ftb';
    }
    return code;
  }

  bool get isActive {
    if (statusFlags != null) {
      return statusFlags!.isActive;
    }
    return obdStatusLabel == 'Stored';
  }
}
