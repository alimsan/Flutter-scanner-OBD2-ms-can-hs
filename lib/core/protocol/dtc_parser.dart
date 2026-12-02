import '../models/dtc_result.dart';
import '../models/ecu_module.dart';
import 'dtc_dictionary.dart';

/// Parser respons hex ELM327 untuk protokol Standard OBD-II (SAE J1979) dan UDS (ISO 14229).
class DtcParser {
  DtcParser._();

  static const List<String> _prefixes = ['P', 'C', 'B', 'U'];

  static final RegExp _noisePattern = RegExp(
    r'^(>|OK|SEARCHING\.+|BUS INIT.*|STOPPED|ELM327.*|AT.*)$',
    caseSensitive: false,
  );

  static final RegExp _errorPattern = RegExp(
    r'(NO DATA|CAN ERROR|UNABLE TO CONNECT|BUS ERROR|FB ERROR|DATA ERROR|BUFFER FULL|\?)',
    caseSensitive: false,
  );

  /// Mengembalikan true bila respons ELM327 menandakan gagal komunikasi atau tidak ada data.
  static bool isNoDataOrError(String rawResponse) {
    final cleaned = rawResponse.trim();
    if (cleaned.isEmpty) return true;
    final hasHexBytes = RegExp(r'\b[0-9A-Fa-f]{2}\b').hasMatch(cleaned) ||
        RegExp(r'^[0-9A-Fa-f]{6,}$', multiLine: true).hasMatch(cleaned);
    if (_errorPattern.hasMatch(cleaned) && !hasHexBytes) {
      return true;
    }
    return cleaned.toUpperCase().contains('NO DATA') ||
        cleaned.toUpperCase().contains('CAN ERROR') ||
        cleaned.toUpperCase().contains('UNABLE TO CONNECT');
  }

  /// Mengekstrak Negative Response Code (NRC) dari respons UDS `7F <SID> <NRC>`, jika ada.
  static String? extractUdsNegativeResponseCode(
    String rawResponse, {
    int serviceId = 0x19,
  }) {
    final frames = reassembleCanFrames(rawResponse);
    for (final bytes in frames.values) {
      for (var i = 0; i <= bytes.length - 3; i++) {
        if (bytes[i] == 0x7F && bytes[i + 1] == serviceId) {
          return bytes[i + 2].toRadixString(16).toUpperCase().padLeft(2, '0');
        }
      }
    }
    return null;
  }

  /// Mengubah 2 byte DTC (B1, B2) menjadi kode standar 5 karakter (contoh: `40 31` -> `C0031`, `F0 00` -> `U3000`).
  static String decodeDtcBytes(int b1, int b2) {
    final typeIdx = (b1 >> 6) & 0x03;
    final digit1 = (b1 >> 4) & 0x03;
    final digit2 = b1 & 0x0F;
    final digit34 = b2 & 0xFF;

    final prefix = _prefixes[typeIdx];
    final d2Hex = digit2.toRadixString(16).toUpperCase();
    final b2Hex = digit34.toRadixString(16).toUpperCase().padLeft(2, '0');
    return '$prefix$digit1$d2Hex$b2Hex';
  }

  /// Merakit ulang frame CAN (Single Frame, Raw ISO-TP `10/21`, maupun `AT CAF1` `0:/1:`) per CAN ID.
  static Map<String, List<int>> reassembleCanFrames(String rawResponse) {
    final lines = rawResponse
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll('>', '').trim())
        .where((line) => line.isNotEmpty)
        .toList();

    final parsedLines = <_ParsedCanLine>[];
    for (final line in lines) {
      if (_noisePattern.hasMatch(line) || _errorPattern.hasMatch(line)) {
        continue;
      }
      final parsed = _parseLine(line);
      if (parsed != null) {
        parsedLines.add(parsed);
      }
    }

    final grouped = <String, List<_ParsedCanLine>>{};
    for (final item in parsedLines) {
      grouped.putIfAbsent(item.canId, () => []).add(item);
    }

    final result = <String, List<int>>{};
    for (final entry in grouped.entries) {
      result[entry.key] = _reassembleGroup(entry.value);
    }
    return result;
  }

  static _ParsedCanLine? _parseLine(String line) {
    final compact = line.trim();

    // Format 1: Header + indeks CAF1 berkolon, misal "768 0: 59 02 FF ..." atau "7680:5902FF..."
    final colonWithHeader = RegExp(
      r'^([0-9A-Fa-f]{3}|[0-9A-Fa-f]{8})\s*([0-9A-Fa-f]):\s*(.+)$',
    ).firstMatch(compact);
    if (colonWithHeader != null) {
      final canId = colonWithHeader.group(1)!.toUpperCase();
      final seq = int.parse(colonWithHeader.group(2)!, radix: 16);
      final bytes = _parseHexBytes(colonWithHeader.group(3)!);
      if (bytes.isEmpty) return null;
      return _ParsedCanLine(canId: canId, bytes: bytes, caf1Seq: seq);
    }

    // Format 2: Indeks CAF1 tanpa header (`AT H0`), misal "0: 59 02 FF ..."
    final colonNoHeader = RegExp(r'^([0-9A-Fa-f]):\s*(.+)$').firstMatch(compact);
    if (colonNoHeader != null) {
      final seq = int.parse(colonNoHeader.group(1)!, radix: 16);
      final bytes = _parseHexBytes(colonNoHeader.group(2)!);
      if (bytes.isEmpty) return null;
      return _ParsedCanLine(canId: 'DEFAULT', bytes: bytes, caf1Seq: seq);
    }

    // Format 3: Spaced tokens (`AT S1`), misal "768 10 0B 59 02 FF 40 31 00" atau "768 00B"
    if (compact.contains(' ')) {
      final tokens =
          compact.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      if (tokens.isEmpty) return null;

      var canId = 'DEFAULT';
      var startIdx = 0;
      if (_isCanHeaderToken(tokens.first)) {
        canId = tokens.first.toUpperCase();
        startIdx = 1;
      }

      if (startIdx >= tokens.length) return null;

      // Baris panjang total CAF1 seperti "768 00B"
      if (tokens.length - startIdx == 1 &&
          RegExp(r'^[0-9A-Fa-f]{3}$').hasMatch(tokens[startIdx])) {
        final totalLen = int.parse(tokens[startIdx], radix: 16);
        return _ParsedCanLine(
          canId: canId,
          bytes: const [],
          caf1DeclaredLength: totalLen,
        );
      }

      final bytes = _parseHexTokens(tokens.sublist(startIdx));
      if (bytes.isEmpty) return null;
      return _ParsedCanLine(canId: canId, bytes: bytes);
    }

    // Format 4: Compact hex tanpa spasi (`AT S0`), misal "768100B5902FF403100" atau "76800B"
    final pureHex = compact.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (pureHex.length < 4) return null;

    // Cek header 11-bit (3 char + genap byte) atau 29-bit (8 char + genap byte).
    if (pureHex.length == 6 && RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(pureHex)) {
      // Bisa jadi "76800B" (CAF1 length) atau 3 byte tanpa header (misal "430171").
      final maybeCanId = pureHex.substring(0, 3).toUpperCase();
      final maybeLen = pureHex.substring(3);
      if (maybeCanId.startsWith('7') && maybeLen.startsWith('0')) {
        return _ParsedCanLine(
          canId: maybeCanId,
          bytes: const [],
          caf1DeclaredLength: int.parse(maybeLen, radix: 16),
        );
      }
    }

    // Header 29-bit (8 hex chars) diikuti >= 2 hex chars dan panjang sisa genap
    if (pureHex.length >= 10 &&
        (pureHex.length - 8).isEven &&
        pureHex.startsWith('18')) {
      final canId = pureHex.substring(0, 8).toUpperCase();
      final bytes = _parseHexBytes(pureHex.substring(8));
      return _ParsedCanLine(canId: canId, bytes: bytes);
    }

    // Header 11-bit (3 hex chars) jika panjang ganjil >= 5 (3 + 2*N)
    if (pureHex.length >= 5 && pureHex.length.isOdd) {
      final canId = pureHex.substring(0, 3).toUpperCase();
      final bytes = _parseHexBytes(pureHex.substring(3));
      return _ParsedCanLine(canId: canId, bytes: bytes);
    }

    // Tanpa header (`AT H0`, panjang genap)
    if (pureHex.length.isEven) {
      final bytes = _parseHexBytes(pureHex);
      return _ParsedCanLine(canId: 'DEFAULT', bytes: bytes);
    }

    return null;
  }

  static List<int> _reassembleGroup(List<_ParsedCanLine> lines) {
    // Kasus A: Format AT CAF1 (`00B` + `0:` + `1:` ...)
    final hasCaf1 = lines.any((l) => l.caf1Seq != null);
    if (hasCaf1) {
      int? declaredLen;
      final ordered = <_ParsedCanLine>[];
      for (final l in lines) {
        if (l.caf1DeclaredLength != null) {
          declaredLen = l.caf1DeclaredLength;
        } else if (l.caf1Seq != null) {
          ordered.add(l);
        }
      }
      ordered.sort((a, b) => a.caf1Seq!.compareTo(b.caf1Seq!));
      final payload = <int>[];
      for (final l in ordered) {
        payload.addAll(l.bytes);
      }
      if (declaredLen != null && declaredLen > 0 && payload.length > declaredLen) {
        return payload.sublist(0, declaredLen);
      }
      return payload;
    }

    // Kasus B: Raw ISO-TP Multi-Frame (1X YY ... diikuti 21 ..., 22 ...) atau Single Frame
    final assembled = <int>[];
    int? expectedIsoTpLength;
    var collectingIsoTp = false;

    for (final line in lines) {
      final bytes = line.bytes;
      if (bytes.isEmpty) continue;

      final pciType = (bytes[0] >> 4) & 0x0F;

      // First Frame (0x1X YY ...)
      if (pciType == 0x01 && bytes.length >= 3) {
        expectedIsoTpLength = ((bytes[0] & 0x0F) << 8) | bytes[1];
        collectingIsoTp = true;
        assembled.addAll(bytes.sublist(2));
        continue;
      }

      // Consecutive Frame (0x2X ...)
      if (collectingIsoTp && pciType == 0x02 && bytes.length >= 2) {
        assembled.addAll(bytes.sublist(1));
        if (expectedIsoTpLength != null &&
            assembled.length >= expectedIsoTpLength) {
          return assembled.sublist(0, expectedIsoTpLength);
        }
        continue;
      }

      // Flow control frame (0x3X) jika muncul dari sniffer -> lewati
      if (pciType == 0x03 && bytes.length <= 8) {
        continue;
      }

      // Single Frame ISO-TP (0x0L ...) jika L cocok dengan jumlah byte sisa dan diikuti SID dikenal
      if (pciType == 0x00 && bytes.length >= 2) {
        final sfLen = bytes[0] & 0x0F;
        final remaining = bytes.length - 1;
        if (sfLen > 0 &&
            sfLen <= 7 &&
            sfLen <= remaining &&
            _looksLikeDiagnosticSid(bytes[1])) {
          assembled.addAll(bytes.sublist(1, 1 + sfLen));
          continue;
        }
      }

      // Sudah di-format oleh CAF1 sebagai single-frame payload langsung (misal "59 02 FF ...")
      assembled.addAll(bytes);
    }

    if (expectedIsoTpLength != null &&
        expectedIsoTpLength > 0 &&
        assembled.length > expectedIsoTpLength) {
      return assembled.sublist(0, expectedIsoTpLength);
    }

    return assembled;
  }

  static bool _looksLikeDiagnosticSid(int byte) {
    return byte == 0x41 ||
        byte == 0x43 ||
        byte == 0x47 ||
        byte == 0x4A ||
        byte == 0x44 ||
        byte == 0x53 ||
        byte == 0x54 ||
        byte == 0x58 ||
        byte == 0x59 ||
        byte == 0x61 ||
        byte == 0x62 ||
        byte == 0x7F;
  }

  static bool _isCanHeaderToken(String token) {
    // Header CAN 11-bit selalu 3 karakter hex, atau 29-bit 8 karakter hex.
    return RegExp(r'^[0-9A-Fa-f]{3}$').hasMatch(token) ||
        RegExp(r'^[0-9A-Fa-f]{8}$').hasMatch(token);
  }

  static List<int> _parseHexTokens(List<String> tokens) {
    final result = <int>[];
    for (final token in tokens) {
      if (RegExp(r'^[0-9A-Fa-f]{2}$').hasMatch(token)) {
        result.add(int.parse(token, radix: 16));
      } else if (RegExp(r'^[0-9A-Fa-f]+$').hasMatch(token) &&
          token.length.isEven) {
        result.addAll(_parseHexBytes(token));
      }
    }
    return result;
  }

  static List<int> _parseHexBytes(String text) {
    final cleaned = text.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    final result = <int>[];
    for (var i = 0; i + 1 < cleaned.length; i += 2) {
      result.add(int.parse(cleaned.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  /// Parsing respons Standard OBD-II Mode `03` (`0x43`), `07` (`0x47`), atau `0A` (`0x4A`).
  static List<DtcResult> parseObd2Response(
    String rawResponse, {
    required String moduleName,
    int expectedService = 0x43,
    String statusLabel = 'Stored',
  }) {
    if (isNoDataOrError(rawResponse)) return const [];

    final frames = reassembleCanFrames(rawResponse);
    final results = <DtcResult>[];
    final seen = <String>{};

    for (final entry in frames.entries) {
      final canId = entry.key == 'DEFAULT' ? null : entry.key;
      final bytes = entry.value;
      final sidIndex = bytes.indexOf(expectedService);
      if (sidIndex == -1 || sidIndex + 1 >= bytes.length) continue;

      final afterSid = bytes.sublist(sidIndex + 1);
      if (afterSid.isEmpty) continue;

      // Pada CAN (ISO 15765-4), byte setelah 0x43 adalah jumlah DTC.
      // Jika afterSid.length ganjil dan afterSid[0] * 2 == afterSid.length - 1 (atau 43 00), gunakan count byte.
      var dataStart = 0;
      final countCandidate = afterSid[0];
      if (afterSid.length == 1 && countCandidate == 0) {
        continue;
      }
      if (afterSid.isNotEmpty &&
          (afterSid.length - 1 == countCandidate * 2 ||
              (afterSid.length.isOdd && countCandidate <= 20))) {
        dataStart = 1;
      }

      for (var i = dataStart; i + 1 < afterSid.length; i += 2) {
        final b1 = afterSid[i];
        final b2 = afterSid[i + 1];
        if (b1 == 0x00 && b2 == 0x00) continue;

        final code = decodeDtcBytes(b1, b2);
        final key = '${canId ?? ''}_$code';
        if (!seen.add(key)) continue;

        results.add(
          DtcResult(
            code: code,
            description: DtcDictionary.describeCode(code),
            moduleName: moduleName,
            sourceCanId: canId,
            protocol: DiagnosticProtocol.obd2,
            obdStatusLabel: statusLabel,
            rawHex:
                '${_hex(b1)} ${_hex(b2)}',
          ),
        );
      }
    }

    return results;
  }

  /// Parsing respons UDS Service `0x19` Subfunction `0x02` (`59 02 <Mask> [B1 B2 B3 B4]...`).
  static List<DtcResult> parseUdsResponse(
    String rawResponse, {
    required String moduleName,
  }) {
    if (isNoDataOrError(rawResponse)) return const [];

    final frames = reassembleCanFrames(rawResponse);
    final results = <DtcResult>[];
    final seen = <String>{};

    for (final entry in frames.entries) {
      final canId = entry.key == 'DEFAULT' ? null : entry.key;
      final bytes = entry.value;

      // Cari header respons positif 59 02 <StatusAvailabilityMask>
      var start = -1;
      for (var i = 0; i <= bytes.length - 3; i++) {
        if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) {
          start = i + 3; // Lewati 59, 02, dan StatusAvailabilityMask
          break;
        }
      }
      if (start == -1 || start >= bytes.length) continue;

      for (var i = start; i + 3 < bytes.length; i += 4) {
        final b1 = bytes[i];
        final b2 = bytes[i + 1];
        final b3 = bytes[i + 2]; // Failure Type Byte (FTB)
        final b4 = bytes[i + 3]; // Status Byte

        if (b1 == 0x00 && b2 == 0x00 && b3 == 0x00 && b4 == 0x00) continue;

        final code = decodeDtcBytes(b1, b2);
        final ftb = _hex(b3);
        final statusFlags = DtcStatusFlags.fromByte(b4);
        final key = '${canId ?? ''}_${code}_$ftb';
        if (!seen.add(key)) continue;

        results.add(
          DtcResult(
            code: code,
            ftb: ftb,
            ftbDescription: DtcDictionary.describeFtb(ftb),
            statusByte: b4,
            statusFlags: statusFlags,
            description: DtcDictionary.describeCode(code),
            moduleName: moduleName,
            sourceCanId: canId,
            protocol: DiagnosticProtocol.uds,
            rawHex: '${_hex(b1)} ${_hex(b2)} $ftb ${_hex(b4)}',
          ),
        );
      }
    }

    return results;
  }

  /// Mengecek apakah respons berisi positive Service ID tertentu (misal `0x58` atau `0x53`).
  static bool hasPositiveSid(String rawResponse, int positiveSid) {
    if (isNoDataOrError(rawResponse)) return false;
    final frames = reassembleCanFrames(rawResponse);
    for (final bytes in frames.values) {
      if (bytes.contains(positiveSid)) return true;
    }
    return false;
  }

  /// Parsing respons KWP2000-over-CAN Service `0x18` (`58 <count> [B1 B2 Status]...`).
  static List<DtcResult> parseKwp18Response(
    String rawResponse, {
    required String moduleName,
  }) {
    if (isNoDataOrError(rawResponse)) return const [];

    final frames = reassembleCanFrames(rawResponse);
    final results = <DtcResult>[];
    final seen = <String>{};

    for (final entry in frames.entries) {
      final canId = entry.key == 'DEFAULT' ? null : entry.key;
      final bytes = entry.value;
      final sidIndex = bytes.indexOf(0x58);
      if (sidIndex == -1 || sidIndex + 1 >= bytes.length) continue;

      final afterSid = bytes.sublist(sidIndex + 1);
      if (afterSid.isEmpty) continue;
      if (afterSid.length == 1 && afterSid[0] == 0) continue;

      var dataStart = 0;
      final countCandidate = afterSid[0];
      if (afterSid.length - 1 == countCandidate * 3 ||
          ((afterSid.length - 1) % 3 == 0 && countCandidate <= 30)) {
        dataStart = 1;
      }

      for (var i = dataStart; i + 2 < afterSid.length; i += 3) {
        final b1 = afterSid[i];
        final b2 = afterSid[i + 1];
        final status = afterSid[i + 2];
        if (b1 == 0x00 && b2 == 0x00) continue;

        final code = decodeDtcBytes(b1, b2);
        final key = '${canId ?? ''}_$code';
        if (!seen.add(key)) continue;

        results.add(
          DtcResult(
            code: code,
            statusByte: status,
            statusFlags: DtcStatusFlags.fromByte(status),
            description: DtcDictionary.describeCode(code),
            moduleName: moduleName,
            sourceCanId: canId,
            protocol: DiagnosticProtocol.uds,
            rawHex: '${_hex(b1)} ${_hex(b2)} ${_hex(status)}',
          ),
        );
      }
    }

    return results;
  }

  /// Parsing respons KWP2000-over-CAN Service `0x13` (`53 <count> [B1 B2]...`).
  static List<DtcResult> parseKwp13Response(
    String rawResponse, {
    required String moduleName,
  }) {
    if (isNoDataOrError(rawResponse)) return const [];

    final frames = reassembleCanFrames(rawResponse);
    final results = <DtcResult>[];
    final seen = <String>{};

    for (final entry in frames.entries) {
      final canId = entry.key == 'DEFAULT' ? null : entry.key;
      final bytes = entry.value;
      final sidIndex = bytes.indexOf(0x53);
      if (sidIndex == -1 || sidIndex + 1 >= bytes.length) continue;

      final afterSid = bytes.sublist(sidIndex + 1);
      if (afterSid.isEmpty) continue;
      if (afterSid.length == 1 && afterSid[0] == 0) continue;

      var dataStart = 0;
      final countCandidate = afterSid[0];
      if (afterSid.length - 1 == countCandidate * 2 ||
          (afterSid.length.isOdd && countCandidate <= 20)) {
        dataStart = 1;
      }

      for (var i = dataStart; i + 1 < afterSid.length; i += 2) {
        final b1 = afterSid[i];
        final b2 = afterSid[i + 1];
        if (b1 == 0x00 && b2 == 0x00) continue;

        final code = decodeDtcBytes(b1, b2);
        final key = '${canId ?? ''}_$code';
        if (!seen.add(key)) continue;

        results.add(
          DtcResult(
            code: code,
            description: DtcDictionary.describeCode(code),
            moduleName: moduleName,
            sourceCanId: canId,
            protocol: DiagnosticProtocol.uds,
            obdStatusLabel: 'Stored (KWP)',
            rawHex: '${_hex(b1)} ${_hex(b2)}',
          ),
        );
      }
    }

    return results;
  }

  static String _hex(int value) =>
      (value & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');
}

class _ParsedCanLine {
  const _ParsedCanLine({
    required this.canId,
    required this.bytes,
    this.caf1Seq,
    this.caf1DeclaredLength,
  });

  final String canId;
  final List<int> bytes;
  final int? caf1Seq;
  final int? caf1DeclaredLength;
}
