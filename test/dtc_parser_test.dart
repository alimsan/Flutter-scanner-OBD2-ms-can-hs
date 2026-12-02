import 'package:flutter_test/flutter_test.dart';
import 'package:forlims_obd/core/protocol/dtc_parser.dart';

void main() {
  group('DtcParser.decodeDtcBytes', () {
    test('mendekode C0031 dari hex 40 31 sesuai blueprint', () {
      expect(DtcParser.decodeDtcBytes(0x40, 0x31), 'C0031');
    });

    test('mendekode U3000 dari hex F0 00 sesuai blueprint', () {
      expect(DtcParser.decodeDtcBytes(0xF0, 0x00), 'U3000');
    });

    test('mendekode P0171 dan B1318 dengan benar', () {
      expect(DtcParser.decodeDtcBytes(0x01, 0x71), 'P0171');
      expect(DtcParser.decodeDtcBytes(0x93, 0x18), 'B1318');
    });
  });

  group('DtcParser.parseUdsResponse', () {
    test('merakit multi-frame ISO-TP Section 6 blueprint (C0031 & U3000:49)', () {
      const raw = '768 10 0B 59 02 FF 40 31 00\r768 21 09 F0 00 49 09';

      final dtcs = DtcParser.parseUdsResponse(raw, moduleName: 'ABS');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'C0031');
      expect(dtcs[0].displayCode, 'C0031');
      expect(dtcs[0].ftb, '00');
      expect(dtcs[0].statusByte, 0x09);
      expect(dtcs[0].sourceCanId, '768');

      expect(dtcs[1].code, 'U3000');
      expect(dtcs[1].ftb, '49');
      expect(dtcs[1].displayCode, 'U3000:49');
      expect(dtcs[1].statusByte, 0x09);
      expect(dtcs[1].statusFlags?.testFailed, isTrue);
      expect(dtcs[1].statusFlags?.confirmed, isTrue);
      expect(dtcs[1].sourceCanId, '768');
    });

    test('merakit multi-frame tanpa spasi (AT S0)', () {
      const raw = '768100B5902FF403100\r7682109F0004909';

      final dtcs = DtcParser.parseUdsResponse(raw, moduleName: 'ABS');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'C0031');
      expect(dtcs[1].displayCode, 'U3000:49');
    });

    test('merakit format AT CAF1 (00B + 0: + 1:)', () {
      const raw = '768 00B\r768 0: 59 02 FF 40 31 00\r768 1: 09 F0 00 49 09';

      final dtcs = DtcParser.parseUdsResponse(raw, moduleName: 'ABS');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'C0031');
      expect(dtcs[1].displayCode, 'U3000:49');
    });

    test('mengekstrak Negative Response Code (7F 19 12)', () {
      const raw = '768 03 7F 19 12';
      expect(DtcParser.extractUdsNegativeResponseCode(raw), '12');
    });
  });

  group('DtcParser.parseObd2Response', () {
    test('mengembalikan list kosong jika 43 00', () {
      const raw = '7E8 02 43 00';
      final dtcs = DtcParser.parseObd2Response(raw, moduleName: 'Engine');
      expect(dtcs, isEmpty);
    });

    test('membaca P0171 dan P0300 dari respons CAN OBD-II', () {
      const raw = '7E8 06 43 02 01 71 03 00';
      final dtcs = DtcParser.parseObd2Response(raw, moduleName: 'Engine');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'P0171');
      expect(dtcs[0].sourceCanId, '7E8');
      expect(dtcs[1].code, 'P0300');
    });

    test('membaca respons multi-ECU (7E8 dan 7E9)', () {
      const raw = '7E8 04 43 01 01 71\r7E9 04 43 01 07 00';
      final dtcs = DtcParser.parseObd2Response(raw, moduleName: 'Engine/TCM');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'P0171');
      expect(dtcs[0].sourceCanId, '7E8');
      expect(dtcs[1].code, 'P0700');
      expect(dtcs[1].sourceCanId, '7E9');
    });
  });

  group('DtcParser KWP2000-over-CAN (Toyota / Daihatsu)', () {
    test('membaca respons Service 0x18 (58 <count> [B1 B2 Status])', () {
      const raw = '7B8 10 08 58 02 42 05 09 52\r7B8 21 01 08 00 00 00 00 00';
      final dtcs = DtcParser.parseKwp18Response(raw, moduleName: 'ABS Toyota');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'C0205');
      expect(dtcs[0].statusByte, 0x09);
      expect(dtcs[0].sourceCanId, '7B8');
      expect(dtcs[1].code, 'C1201');
      expect(dtcs[1].statusByte, 0x08);
    });

    test('membaca respons Service 0x13 (53 <count> [B1 B2])', () {
      const raw = '7B8 06 53 02 42 00 42 05';
      final dtcs = DtcParser.parseKwp13Response(raw, moduleName: 'ABS Daihatsu');

      expect(dtcs, hasLength(2));
      expect(dtcs[0].code, 'C0200');
      expect(dtcs[1].code, 'C0205');
    });
  });
}
