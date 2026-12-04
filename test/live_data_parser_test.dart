import 'package:flutter_test/flutter_test.dart';
import 'package:forlims_obd/core/models/ecu_module.dart';
import 'package:forlims_obd/core/models/live_sensor.dart';
import 'package:forlims_obd/core/protocol/live_data_parser.dart';

void main() {
  final defaults = LiveSensorSpec.defaultSpecs();
  LiveSensorSpec specById(String id) =>
      defaults.firstWhere((element) => element.id == id);

  group('LiveDataParser', () {
    test('membaca ECT dari OBD-II 01 05 dan UDS 22 F4 05', () {
      final ect = specById('ect');

      final obdReading = LiveDataParser.parseSensorResponse(
        ect,
        '01 05',
        '7E8 03 41 05 80',
      );
      expect(obdReading.isSupported, isTrue);
      expect(obdReading.value, 88.0);

      final udsReading = LiveDataParser.parseSensorResponse(
        ect,
        '22 F4 05',
        '7E8 04 62 F4 05 80',
      );
      expect(udsReading.isSupported, isTrue);
      expect(udsReading.value, 88.0);
    });

    test('membaca OIT/EOT 1-byte (01 5C) dan 2-byte UDS (22 13 10)', () {
      final oit = specById('oit');

      final obdReading = LiveDataParser.parseSensorResponse(
        oit,
        '01 5C',
        '7E8 03 41 5C 86',
      );
      expect(obdReading.isSupported, isTrue);
      expect(obdReading.value, 94.0);

      final udsReading = LiveDataParser.parseSensorResponse(
        oit,
        '22 13 10',
        '7E8 05 62 13 10 34 58',
      );
      expect(udsReading.isSupported, isTrue);
      expect(udsReading.value, 94.0);

      final fordOitReading = LiveDataParser.parseSensorResponse(
        oit,
        '22 03 F3',
        '7E8 04 62 03 F3 86',
      );
      expect(fordOitReading.isSupported, isTrue);
      expect(fordOitReading.value, 94.0);
    });

    test('membaca kecepatan roda ABS UDS 1-byte dan 2-byte', () {
      final wsFl = specById('ws_fl');
      expect(wsFl.commands.first, '22 2B 06');

      final oneByte = LiveDataParser.parseSensorResponse(
        wsFl,
        '22 2B 06',
        '768 04 62 2B 06 20',
      );
      expect(oneByte.isSupported, isTrue);
      expect(oneByte.value, 32.0);

      final twoBytes = LiveDataParser.parseSensorResponse(
        wsFl,
        '22 2B 06',
        '768 05 62 2B 06 0C 80',
      );
      expect(twoBytes.isSupported, isTrue);
      expect(twoBytes.value, 32.0);
    });

    test('membaca RPM dan tegangan aki AT RV', () {
      final rpm = specById('rpm');
      final rpmReading = LiveDataParser.parseSensorResponse(
        rpm,
        '01 0C',
        '7E8 04 41 0C 0C D0',
      );
      expect(rpmReading.isSupported, isTrue);
      expect(rpmReading.value, 820.0);

      final batt = specById('batt');
      final battReading = LiveDataParser.parseSensorResponse(
        batt,
        'AT RV',
        '12.7V',
      );
      expect(battReading.isSupported, isTrue);
      expect(battReading.value, 12.7);

      final tps = specById('tps');
      final tpsReading = LiveDataParser.parseSensorResponse(
        tps,
        '01 11',
        '7E8 03 41 11 26',
      );
      expect(tpsReading.isSupported, isTrue);
      expect(tpsReading.value, closeTo(14.9, 0.1));
    });

    test('menangani UDS Negative Response Code 7F 22 31 dengan aman', () {
      final wsFl = specById('ws_fl');
      final reading = LiveDataParser.parseSensorResponse(
        wsFl,
        '22 2B 07',
        '768 03 7F 22 31',
      );
      expect(reading.isSupported, isFalse);
      expect(reading.value, isNull);
      expect(reading.note, contains('0x31'));
    });

    test('membaca blok 4 roda ABS Toyota/Daihatsu Mode 21 03 (4x1-byte dan 4x2-byte)', () {
      final toyotaSpecs =
          LiveSensorSpec.specsForBrand(VehicleBrandPreset.toyotaDaihatsu);
      LiveSensorSpec toyotaById(String id) =>
          toyotaSpecs.firstWhere((e) => e.id == id);

      const raw4x1 = '7B8 06 61 03 00 20 20 20';
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_fl'), '21 03', raw4x1)
            .value,
        0.0,
      );
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_fr'), '21 03', raw4x1)
            .value,
        32.0,
      );
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_rl'), '21 03', raw4x1)
            .value,
        32.0,
      );
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_rr'), '21 03', raw4x1)
            .value,
        32.0,
      );

      // Multi-frame 4x2-byte (FL=0.0, FR=32.0, RL=32.0, RR=32.0)
      const raw4x2 = '7B8 10 0A 61 03 00 00 0C 80\r7B8 21 0C 80 0C 80 00 00 00';
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_fl'), '21 03', raw4x2)
            .value,
        0.0,
      );
      expect(
        LiveDataParser.parseSensorResponse(toyotaById('ws_rr'), '21 03', raw4x2)
            .value,
        32.0,
      );
    });
  });
}
