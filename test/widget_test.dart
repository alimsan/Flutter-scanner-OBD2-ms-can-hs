import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forlims_obd/core/bluetooth/mock_obd_connection.dart';
import 'package:forlims_obd/main.dart';
import 'package:forlims_obd/state/obd_app_controller.dart';

void main() {
  testWidgets(
      'Menampilkan 5 tab utama, scan DTC, Live Data, dan Service Throttle Relearn',
      (WidgetTester tester) async {
    final controller = ObdAppController(
      initialConnection: MockObdConnection(),
    );

    await tester.pumpWidget(ForLimsObdApp(controller: controller));

    expect(find.text('Koneksi'), findsOneWidget);
    expect(find.text('Scanner'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('Service'), findsOneWidget);
    expect(find.text('Terminal'), findsOneWidget);

    await tester.runAsync(() async {
      await controller.startSimulationMode();
    });
    await tester.pumpAndSettle();

    expect(find.text('Buka Scanner'), findsOneWidget);

    await tester.tap(find.text('Scanner'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await controller.scanAbsQuick();
    });
    await tester.pumpAndSettle();

    expect(controller.allDtcs.map((d) => d.displayCode), ['C0031', 'U3000:49']);

    await tester.scrollUntilVisible(
      find.text('U3000:49'),
      300,
      scrollable: find.byType(Scrollable).last,
    );

    expect(find.text('C0031'), findsOneWidget);
    expect(find.text('U3000:49'), findsOneWidget);

    await tester.tap(find.text('Live'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await controller.pollLiveOnce();
    });
    await tester.pumpAndSettle();

    expect(controller.liveReadings['ect']?.value, 88.0);
    expect(controller.liveReadings['oit']?.value, 94.0);
    expect(controller.liveReadings['ws_fl']?.value, 0.0);
    expect(controller.liveReadings['ws_fr']?.value, 32.0);
    expect(find.text('Anomali / Drop'), findsOneWidget);

    await tester.tap(find.text('Service'));
    await tester.pumpAndSettle();

    expect(find.text('Throttle Body & Idle Relearn'), findsOneWidget);

    await tester.runAsync(() async {
      await controller.pollServiceSensorsOnce();
      final resetResult = await controller.runPcmThrottleReset();
      expect(resetResult?.ecuResetSucceeded, isTrue);
    });
    await tester.pumpAndSettle();

    expect(controller.liveReadings['tps']?.value, closeTo(14.9, 0.1));

    controller.dispose();
  });
}
