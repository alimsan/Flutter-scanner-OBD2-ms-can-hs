import '../models/live_sensor.dart';
import 'dtc_parser.dart';

/// Parser respons Live Data OBD-II Mode `01`, UDS Service `0x22`, dan `AT RV`.
class LiveDataParser {
  LiveDataParser._();

  /// Mem-parsing respons mentah ELM327 untuk satu [spec] dan [command].
  static LiveSensorReading parseSensorResponse(
    LiveSensorSpec spec,
    String command,
    String rawResponse, {
    DateTime? timestamp,
  }) {
    final now = timestamp ?? DateTime.now();
    final cleanCmd = command.trim().toUpperCase();
    final cleanRaw = rawResponse.trim();

    if (spec.formula == LiveFormulaType.voltage || cleanCmd == 'AT RV') {
      final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(cleanRaw);
      if (match == null) {
        return LiveSensorReading(
          spec: spec,
          rawHex: cleanRaw,
          activeCommand: cleanCmd,
          updatedAt: now,
          isSupported: false,
          note: 'Tegangan adapter tidak terbaca ($cleanRaw)',
        );
      }
      return LiveSensorReading(
        spec: spec,
        value: double.parse(match.group(1)!),
        rawHex: cleanRaw,
        activeCommand: cleanCmd,
        updatedAt: now,
        isSupported: true,
      );
    }

    if (DtcParser.isNoDataOrError(cleanRaw)) {
      return LiveSensorReading(
        spec: spec,
        rawHex: cleanRaw,
        activeCommand: cleanCmd,
        updatedAt: now,
        isSupported: false,
        note: 'NO DATA / ECU tidak merespons $cleanCmd',
      );
    }

    final frames = DtcParser.reassembleCanFrames(cleanRaw);
    final cmdBytes = _parseCommandBytes(cleanCmd);
    if (cmdBytes.isEmpty) {
      return LiveSensorReading(
        spec: spec,
        rawHex: cleanRaw,
        activeCommand: cleanCmd,
        updatedAt: now,
        isSupported: false,
        note: 'Format perintah PID tidak valid: $cleanCmd',
      );
    }

    final sid = cmdBytes[0];
    final expectedPositiveSid = (sid + 0x40) & 0xFF;

    for (final bytes in frames.values) {
      // Cek Negative Response (7F <SID> <NRC>)
      for (var i = 0; i <= bytes.length - 3; i++) {
        if (bytes[i] == 0x7F && bytes[i + 1] == sid) {
          final nrc = bytes[i + 2]
              .toRadixString(16)
              .toUpperCase()
              .padLeft(2, '0');
          return LiveSensorReading(
            spec: spec,
            rawHex: _bytesToHex(bytes),
            activeCommand: cleanCmd,
            updatedAt: now,
            isSupported: false,
            note: 'Tidak didukung ECU (NRC 0x$nrc)',
          );
        }
      }

      // Cari header positif: [0x41, PID], [0x61, PID], atau [0x62, DID_HI, DID_LO]
      final payload = _extractPayloadAfterHeader(
        bytes,
        expectedPositiveSid,
        cmdBytes.sublist(1),
      );
      if (payload != null && payload.isNotEmpty) {
        final value = _decodeFormula(
          spec,
          sid,
          payload,
        );
        if (value != null) {
          return LiveSensorReading(
            spec: spec,
            value: value,
            rawHex: _bytesToHex(bytes),
            activeCommand: cleanCmd,
            updatedAt: now,
            isSupported: true,
          );
        }
      }
    }

    return LiveSensorReading(
      spec: spec,
      rawHex: cleanRaw,
      activeCommand: cleanCmd,
      updatedAt: now,
      isSupported: false,
      note: 'Respons tidak cocok dengan format $cleanCmd',
    );
  }

  static List<int> _parseCommandBytes(String command) {
    final cleaned = command.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (cleaned.length < 2 || cleaned.length.isOdd) return const [];
    final bytes = <int>[];
    for (var i = 0; i + 1 < cleaned.length; i += 2) {
      bytes.add(int.parse(cleaned.substring(i, i + 2), radix: 16));
    }
    return bytes;
  }

  static List<int>? _extractPayloadAfterHeader(
    List<int> bytes,
    int positiveSid,
    List<int> idBytes,
  ) {
    final headerLen = 1 + idBytes.length;
    if (bytes.length <= headerLen) return null;

    for (var i = 0; i <= bytes.length - headerLen - 1; i++) {
      if (bytes[i] != positiveSid) continue;
      var matched = true;
      for (var j = 0; j < idBytes.length; j++) {
        if (bytes[i + 1 + j] != idBytes[j]) {
          matched = false;
          break;
        }
      }
      if (matched) {
        return bytes.sublist(i + headerLen);
      }
    }
    return null;
  }

  static double? _decodeFormula(
    LiveSensorSpec spec,
    int requestSid,
    List<int> payload,
  ) {
    if (payload.isEmpty) return null;
    final a = payload[0];
    final b = payload.length >= 2 ? payload[1] : 0;

    switch (spec.formula) {
      case LiveFormulaType.tempOffset40:
        if (payload.length >= 2) {
          // Banyak PID suhu UDS 2-byte memakai skala ((A*256)+B)/100 - 40.
          final div100 = (((a << 8) | b) / 100.0) - 40.0;
          if (div100 >= -40 && div100 <= 215) return div100;
        }
        return (a - 40).toDouble();
      case LiveFormulaType.rpm:
        if (payload.length < 2) return null;
        return ((a << 8) | b) / 4.0;
      case LiveFormulaType.speedByte:
        return a.toDouble();
      case LiveFormulaType.percentByte:
        return (a * 100.0) / 255.0;
      case LiveFormulaType.wheelSpeedUds:
        final slot = spec.wheelSlotIndex;
        if (requestSid == 0x21 && slot != null) {
          // Format Toyota/Daihatsu ABS Mode 21: 4x2-byte (8+ byte) atau 4x1-byte (4+ byte).
          if (payload.length >= 8 && (slot * 2 + 1) < payload.length) {
            final hi = payload[slot * 2];
            final lo = payload[slot * 2 + 1];
            return ((hi << 8) | lo) / 100.0;
          }
          if (slot < payload.length) {
            return payload[slot].toDouble();
          }
          return null;
        }
        if (payload.length >= 2) {
          return ((a << 8) | b) / 100.0;
        }
        return a.toDouble();
      case LiveFormulaType.voltage:
        return null;
    }
  }

  static String _bytesToHex(List<int> bytes) {
    return bytes
        .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
        .join(' ');
  }
}
