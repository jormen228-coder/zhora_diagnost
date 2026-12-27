import 'package:zhora_diagnost/main.dart';
import 'package:zhora_diagnost/protocol/elm327_adapter.dart';
import 'package:zhora_diagnost/protocol/vag_uds_client.dart';
import 'package:zhora_diagnost/services/coding_time_machine.dart';
import 'package:zhora_diagnost/services/pre_purchase_inspector.dart';
import 'package:zhora_diagnost/services/root_cause_analyzer.dart';
import 'package:zhora_diagnost/transport/mock_vag_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('UDS Auto-Scan + Автоподборщик выявляет скрутку и свежий сброс на Tiguan', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.rolledBackTiguan);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);

    expect(snapshot.vin, MockVagScenario.rolledBackTiguan.vin);
    expect(snapshot.modules.length, 6);
    expect(snapshot.allDtcs.length, greaterThanOrEqualTo(5));

    final report = PrePurchaseInspector().evaluate(snapshot);
    expect(report.verdict, BuyerVerdictLevel.red);
    expect(report.mileageDiscrepancyKm, greaterThan(80000));
    expect(snapshot.metrics.distanceSinceClearKm, 4);
  });

  test('Детектор первопричины объединяет 5 ошибок Octavia в один кластер АКБ', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.weakBatteryOctavia);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(snapshot.allDtcs.length, 5);

    final clusters = RootCauseAnalyzer().analyze(snapshot);
    expect(clusters.length, 1);
    expect(clusters.first.id, 'voltage_cascade');
    expect(clusters.first.consequenceDtcs.length, 4);
  });

  test('Автоподборщик выдаёт зелёный вердикт для чистой Audi A4', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.cleanAudiA4);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final report = PrePurchaseInspector().evaluate(snapshot);

    expect(snapshot.allDtcs, isEmpty);
    expect(report.verdict, BuyerVerdictLevel.green);
    expect(report.estimatedInvestmentRub, 0);
  });

  test('Time Machine меняет бит через UDS 2E 06 00, находит diff и откатывает', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.cleanAudiA4);
    final client = VagUdsClient(Elm327Adapter(transport));
    final tm = CodingTimeMachine();

    final before = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final originalHex = before.codingsByModule['17']!;
    final feature = CodingTimeMachine.popularClusterFeatures.first;
    final initialState = tm.isBitEnabled(originalHex, feature.byteIndex, feature.bitIndex);

    final modifiedHex = tm.setBit(originalHex, feature.byteIndex, feature.bitIndex, !initialState);
    expect(tm.diff(originalHex, modifiedHex).length, 1);

    final written = await client.writeLongCoding(ecuAddress: '17', codingHex: modifiedHex);
    expect(written, isTrue);

    final afterEdit = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(afterEdit.codingsByModule['17'], modifiedHex);

    // Откат на заводскую версию
    final rolledBack = await client.writeLongCoding(ecuAddress: '17', codingHex: originalHex);
    expect(rolledBack, isTrue);

    final afterRollback = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(afterRollback.codingsByModule['17'], originalHex);
  });

  testWidgets('ZhoraDiagnostApp рендерится и запускает стартовый экран', (tester) async {
    await tester.pumpWidget(const ZhoraDiagnostApp());
    expect(find.text('Жора Диагност'), findsOneWidget);
    expect(find.text('Скан и причины'), findsOneWidget);
    expect(find.text('Подборщик'), findsOneWidget);
    expect(find.text('Здоровье'), findsOneWidget);
    expect(find.text('Time Machine'), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
