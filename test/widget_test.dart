import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhora_diagnost/main.dart';
import 'package:zhora_diagnost/models/vehicle_snapshot.dart';
import 'package:zhora_diagnost/protocol/elm327_adapter.dart';
import 'package:zhora_diagnost/protocol/vag_dtc_dictionary.dart';
import 'package:zhora_diagnost/protocol/vag_uds_client.dart';
import 'package:zhora_diagnost/services/coding_time_machine.dart';
import 'package:zhora_diagnost/services/garage_repository.dart';
import 'package:zhora_diagnost/services/live_data_service.dart';
import 'package:zhora_diagnost/services/pdf_report_generator.dart';
import 'package:zhora_diagnost/services/pre_purchase_inspector.dart';
import 'package:zhora_diagnost/services/root_cause_analyzer.dart';
import 'package:zhora_diagnost/transport/mock_vag_transport.dart';

void main() {
  test('База VAG DTC содержит 150+ кодов и корректно декодирует P/C/B/U', () {
    expect(VagDtcDictionary.totalEntries, greaterThanOrEqualTo(150));
    expect(VagDtcDictionary.decodeStandardCode(0x00, 0x16), 'P0016');
    expect(VagDtcDictionary.decodeStandardCode(0x51, 0x12), 'C1112');
    expect(VagDtcDictionary.decodeStandardCode(0x90, 0xCD), 'B10CD');
    expect(VagDtcDictionary.decodeStandardCode(0xD1, 0x13), 'U1113');
  });

  test('ISO-TP парсер склеивает многопакетный ответ ELM327 (0:/1:/2:), сырой 1x/2x и 7F xx 78', () {
    // 1. ELM327 multi-line с длиной 014 (20 байт = 62 F1 90 + 17 ASCII символов VIN) и паддингом 55
    const elmMulti = '''
014
0: 62 F1 90 57 56 47
1: 5A 5A 5A 35 4E 5A 4A
2: 57 38 34 32 31 30 39 55
''';
    final parsedElm = Elm327Adapter.parseIsoTpResponse(elmMulti);
    expect(parsedElm.length, 20);
    expect(parsedElm.sublist(0, 3), [0x62, 0xF1, 0x90]);
    expect(String.fromCharCodes(parsedElm.sublist(3)), 'WVGZZZ5NZJW842109');

    // 2. Сырой ISO-TP (First Frame 10 14 + Consecutive 21/22)
    const rawIsoTp = '''
10 14 62 F1 90 57 56 47
21 5A 5A 5A 35 4E 5A 4A
22 57 38 34 32 31 30 39
''';
    final parsedRaw = Elm327Adapter.parseIsoTpResponse(rawIsoTp);
    expect(parsedRaw.length, 20);
    expect(String.fromCharCodes(parsedRaw.sublist(3)), 'WVGZZZ5NZJW842109');

    // 3. Фильтрация UDS 7F 2E 78 (Response Pending) перед позитивным 6E 06 00
    const pendingThenOk = '7F 2E 78\n6E 06 00';
    expect(Elm327Adapter.parseIsoTpResponse(pendingThenOk), [0x6E, 0x06, 0x00]);
    expect(Elm327Adapter.isResponsePendingOnly(Elm327Adapter.parseIsoTpResponse('7F 2E 78')), isTrue);
  });

  test('UDS Security Access (27 03 / 27 04) принимает верный VAG PIN и отклоняет неверный', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.cleanAudiA4);
    await transport.connect();
    final client = VagUdsClient(Elm327Adapter(transport));

    final okRes = await client.requestSecurityAccess(ecuAddress: '09', loginPin: '31347');
    expect(okRes.granted, isTrue);
    expect(okRes.seedHex, isNotNull);
    expect(okRes.keyHex, isNotNull);

    final badRes = await client.requestSecurityAccess(ecuAddress: '09', loginPin: '99999');
    expect(badRes.granted, isFalse);
    expect(badRes.message, contains('0x35'));
  });

  test('Tiguan 2.0 TSI (многопакетный ISO-TP): 10 блоков, скрутка пробега и свежий сброс', () async {
    final transport = MockVagTransport(
      scenario: MockVagScenario.rolledBackTiguan,
      multiFrameMode: true,
    );
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);

    expect(snapshot.vin, MockVagScenario.rolledBackTiguan.vin);
    expect(snapshot.modules.length, 10);
    expect(snapshot.allDtcs.length, greaterThanOrEqualTo(5));

    final report = PrePurchaseInspector().evaluate(snapshot);
    expect(report.verdict, BuyerVerdictLevel.red);
    expect(report.mileageDiscrepancyKm, greaterThan(80000));
    expect(snapshot.metrics.distanceSinceClearKm, 4);
  });

  test('Octavia A7: Детектор первопричины объединяет 6 ошибок в один кластер АКБ', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.weakBatteryOctavia);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(snapshot.allDtcs.length, 6);

    final clusters = RootCauseAnalyzer().analyze(snapshot);
    expect(clusters.length, 1);
    expect(clusters.first.id, 'voltage_cascade');
    expect(clusters.first.consequenceDtcs.length, 5);
  });

  test('Audi A4 B9: чистая диагностика и зелёный вердикт', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.cleanAudiA4);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final report = PrePurchaseInspector().evaluate(snapshot);

    expect(snapshot.allDtcs, isEmpty);
    expect(report.verdict, BuyerVerdictLevel.green);
    expect(report.estimatedInvestmentRub, 0);
  });

  test('Passat B8 2.0 TDI: распознаёт забитый DPF (46.8 г) и отказ Haldex C1112', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.passatDieselDpf);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(snapshot.metrics.dpfSootMassG, closeTo(46.8, 0.1));

    final clusters = RootCauseAnalyzer().analyze(snapshot);
    final ids = clusters.map((c) => c.id).toSet();
    expect(ids, containsAll(['tdi_dpf_egr', 'haldex_pump']));

    final report = PrePurchaseInspector().evaluate(snapshot);
    expect(report.verdict, BuyerVerdictLevel.red);
  });

  test('Golf 7 GTI: находит недодув P0299 и фиксирует разницу наддува в Live Data', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.golfGtiBoostLeak);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final clusters = RootCauseAnalyzer().analyze(snapshot);
    expect(clusters.any((c) => c.id == 'turbo_boost'), isTrue);

    var maxGap = 0.0;
    for (var i = 0; i < 6; i++) {
      final f = await client.readLiveTelemetryFrame();
      final gap = f.targetBoostBar - f.actualBoostBar;
      if (gap > maxGap) maxGap = gap;
    }
    expect(maxGap, greaterThan(0.2));
  });

  test('Skoda Rapid 1.6 MPI: разделяет пропуски 3-го цилиндра, подсос ВКГ и датчик ABS', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.rapidMisfirePcv);
    final client = VagUdsClient(Elm327Adapter(transport));

    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final clusters = RootCauseAnalyzer().analyze(snapshot);
    final ids = clusters.map((c) => c.id).toSet();

    expect(ids, containsAll(['cylinder_misfire', 'pcv_air_leak', 'abs_wheel_sensor']));
    final misfire = clusters.firstWhere((c) => c.id == 'cylinder_misfire');
    expect(misfire.title, contains('№3'));
  });

  test('LiveDataService формирует корректный CSV-лог заезда', () async {
    final service = LiveDataService();
    final csvEmpty = service.exportCsv(vehicleLabel: 'VW Golf GTI', vin: 'WVW123');
    expect(csvEmpty, contains('TargetBoost_bar,ActualBoost_bar'));
    expect(csvEmpty, contains('Жора Диагност'));
  });

  test('VehicleSnapshot корректно сериализуется в JSON и восстанавливается обратно', () async {
    final transport = MockVagTransport(scenario: MockVagScenario.passatDieselDpf);
    final client = VagUdsClient(Elm327Adapter(transport));
    final original = await client.runAutoScan(vehicleLabel: transport.scenario.title, note: 'Тест JSON');

    final encoded = jsonEncode(original.toJson());
    final restored = VehicleSnapshot.fromJson(jsonDecode(encoded) as Map<String, dynamic>);

    expect(restored.vin, original.vin);
    expect(restored.modules.length, original.modules.length);
    expect(restored.allDtcs.length, original.allDtcs.length);
    expect(restored.metrics.dpfSootMassG, original.metrics.dpfSootMassG);
    expect(restored.codingsByModule['09'], original.codingsByModule['09']);
  });

  test('GarageRepository создаёт карточку авто и обновляет интервал масла при добавлении ТО', () async {
    final garage = GarageRepository();
    final car = garage.ensureVehicle(
      vin: 'TESTVIN1234567890',
      defaultName: 'VW Tiguan 2.0 TSI',
      currentMileageKm: 120000,
    );
    expect(car.serviceLogs, isNotEmpty);

    await garage.addServiceLog(
      car.vin,
      ServiceLogEntry(
        id: 'to_1',
        date: DateTime.now(),
        mileageKm: 120000,
        title: 'Свежее масло ДВС',
        costRub: 10500,
      ),
      isEngineOil: true,
    );

    final updated = garage.ensureVehicle(
      vin: car.vin,
      defaultName: car.name,
      currentMileageKm: 120000,
    );
    expect(updated.lastOilChangeKm, 120000);
    expect(updated.serviceLogs.length, 2);
  });

  test('Long Coding Helper + Time Machine работает с блоком 09 BCM (с Security Access + 7F 2E 78)', () async {
    expect(CodingTimeMachine.allFeatures.length, greaterThanOrEqualTo(20));

    final transport = MockVagTransport(scenario: MockVagScenario.cleanAudiA4);
    final client = VagUdsClient(Elm327Adapter(transport));
    final tm = CodingTimeMachine();

    final before = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final originalBcm = before.codingsByModule['09']!;
    final feature = CodingTimeMachine.featuresForEcu('09').first;
    final initBit = tm.isBitEnabled(originalBcm, feature.byteIndex, feature.bitIndex);

    final modified = tm.setBit(originalBcm, feature.byteIndex, feature.bitIndex, !initBit);
    expect(tm.diff(originalBcm, modified).length, 1);

    expect(await client.writeLongCoding(ecuAddress: '09', codingHex: modified), isTrue);
    final afterEdit = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(afterEdit.codingsByModule['09'], modified);

    expect(await client.writeLongCoding(ecuAddress: '09', codingHex: originalBcm), isTrue);
    final afterRollback = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    expect(afterRollback.codingsByModule['09'], originalBcm);
  });

  test('PdfReportGenerator генерирует валидный PDF-файл с кириллицей и калькулятором торга', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final transport = MockVagTransport(scenario: MockVagScenario.rolledBackTiguan);
    final client = VagUdsClient(Elm327Adapter(transport));
    final snapshot = await client.runAutoScan(vehicleLabel: transport.scenario.title);
    final report = PrePurchaseInspector().evaluate(snapshot);

    final pdfBytes = await PdfReportGenerator().buildBuyerReportPdf(
      snapshot: snapshot,
      report: report,
      selectedExtras: [PrePurchaseReport.standardExtras.first],
    );

    expect(pdfBytes.length, greaterThan(10000));
    expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
  });

  testWidgets('ZhoraDiagnostApp (Apple UI): 6 разделов, светлая/тёмная тема, шторка и гид', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZhoraDiagnostApp());
    expect(find.text('Жора Диагност'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Схема блоков'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Главные причины'), 200);
    expect(find.text('Главные причины'), findsOneWidget);

    // По умолчанию активна светлая тема Apple -> переключаем в спокойную тёмную
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.dark_mode_outlined));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.wb_sunny_outlined), findsOneWidget);

    // Открываем и закрываем гид подключения адаптера
    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expect(find.text('Подключение адаптера'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();

    // Проходим по всем остальным 5 вкладкам
    await tester.tap(find.text('Датчики'));
    await tester.pumpAndSettle();
    expect(find.text('Наддув: запрос и факт'), findsOneWidget);

    await tester.tap(find.text('Подбор'));
    await tester.pumpAndSettle();
    expect(find.text('PDF'), findsOneWidget);

    await tester.tap(find.text('Здоровье'));
    await tester.pumpAndSettle();
    expect(find.text('Цепь ГРМ'), findsOneWidget);

    await tester.tap(find.text('Кодинг'));
    await tester.pumpAndSettle();
    expect(find.text('Тест стрелок при запуске (Staging)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Экспертные инструменты'), 250);
    expect(find.text('Экспертные инструменты'), findsOneWidget);

    await tester.tap(find.text('Гараж'));
    await tester.pumpAndSettle();
    expect(find.text('Напоминания ТО'), findsOneWidget);
  });

  testWidgets('Мобильный экран 375x812 (iPhone): все 6 вкладок рендерятся без переполнений', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const ZhoraDiagnostApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    // На мобильном экране меню ⋯ вместо лишних иконок в шапке
    expect(find.byIcon(Icons.more_horiz), findsOneWidget);

    for (final tab in ['Датчики', 'Подбор', 'Здоровье', 'Кодинг', 'Гараж', 'Скан']) {
      await tester.tap(
        find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)),
      );
      await tester.pumpAndSettle();
    }

    // Проверяем шторку ЭБУ (19 Gateway) на 375x812 — не должно быть наложений метаданных DTC
    await tester.scrollUntilVisible(find.text('19'), 220);
    await tester.ensureVisible(find.text('19'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('19'));
    await tester.pumpAndSettle();
    expect(find.text('19 Gateway'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // Проверяем шторку «Коробка DSG» в Подборе на 375x812
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Подбор')),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Коробка DSG (сцепления и перегревы)'), 220);
    await tester.ensureVisible(find.text('Коробка DSG (сцепления и перегревы)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Коробка DSG (сцепления и перегревы)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
  });

  test('ELM327 парсер корректно очищает SEARCHING... и BUS INIT: OK на реальном адаптере', () {
    final resp1 = Elm327Adapter.parseIsoTpResponse('SEARCHING...\n41 31 00 1A');
    expect(resp1, [0x41, 0x31, 0x00, 0x1A]);

    final resp2 = Elm327Adapter.parseIsoTpResponse('BUS INIT: OK\n50 03 00 32 01 F4');
    expect(resp2, [0x50, 0x03, 0x00, 0x32, 0x01, 0xF4]);

    final resp3 = Elm327Adapter.parseIsoTpResponse('SEARCHING...\nNO DATA');
    expect(resp3, isEmpty);
  });

  testWidgets('Полный клик-тест всех кнопок: консоль, 2D-схема, сброс, Live Data, Кодинг, Гараж', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ZhoraDiagnostApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    // 1. UDS/HEX консоль: отправка живой команды, копирование и очистка
    await tester.tap(find.byIcon(Icons.terminal));
    await tester.pumpAndSettle();
    expect(find.text('Консоль UDS / HEX'), findsOneWidget);
    await tester.tap(find.text('Отпр.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Журнал пуст'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 2. Гид подключения -> 3 шага -> переход к выбору адаптера
    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать адаптер'));
    await tester.pumpAndSettle();
    expect(find.text('Адаптер OBD-II'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 3. 2D-схема: клик по «Двигатель» -> мгновенная быстрая карточка -> «Открыть»
    await tester.ensureVisible(find.text('Двигатель').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Двигатель').first);
    await tester.pumpAndSettle();
    expect(find.text('Все блоки'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Открыть'), 180);
    await tester.ensureVisible(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.text('01 Двигатель'), findsAtLeastNWidgets(1));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 4. Сброс ошибок с диалогом подтверждения
    await tester.scrollUntilVisible(find.text('Сбросить'), -250);
    await tester.ensureVisible(find.text('Сбросить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(find.text('Сбросить ошибки ЭБУ?'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Сбросить')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Всё в порядке'), findsOneWidget);

    // 5. Датчики: «Лог» запускает поток и запись в 1 клик -> «Стоп» -> «CSV» -> «Очистить»
    await tester.tap(find.text('Датчики'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Лог'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Стоп'), findsOneWidget);
    expect(find.text('Стоп лог'), findsOneWidget);
    await tester.tap(find.text('Стоп'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить'));
    await tester.pumpAndSettle();

    // 6. Подбор: калькулятор торга + копирование текста
    await tester.tap(find.text('Подбор'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Добавить дефекты осмотра'), 220);
    await tester.ensureVisible(find.text('Добавить дефекты осмотра'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить дефекты осмотра'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Изношенная резина (комплект)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изношенная резина (комплект)'));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано пунктов: 1'), findsOneWidget);

    // 7. Здоровье: клик по снимку в истории открывает шторку подробностей
    await tester.tap(find.text('Здоровье'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Плановое ТО'), 250);
    await tester.ensureVisible(find.text('Плановое ТО'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Плановое ТО'));
    await tester.pumpAndSettle();
    expect(find.text('Напряжение АКБ'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 8. Кодинг: переключение функции -> Security Access -> Откат Time Machine
    await tester.tap(find.text('Кодинг'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Откатить'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Long Coding Helper и Security Access (27)'), 250);
    await tester.ensureVisible(find.text('Long Coding Helper и Security Access (27)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Long Coding Helper и Security Access (27)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Security Access (27)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Security Access (27)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.text('Доступ открыт'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Откатить'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Откатить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Откатить'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Откатить'), findsNothing);

    // 9. Гараж: переименование, госномер, валидация + добавление + удаление ТО
    await tester.tap(find.text('Гараж'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Госномер'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'О777ОО 77');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('О777ОО 77'), findsOneWidget);

    await tester.tap(find.text('ТО'));
    await tester.pumpAndSettle();
    // Проверка валидации пустого поля
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Укажите выполненные работы'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Замена свечей NGK');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    // Открытие и удаление записи ТО
    await tester.scrollUntilVisible(find.text('Замена свечей NGK'), 220);
    await tester.ensureVisible(find.text('Замена свечей NGK'));
    await tester.pumpAndSettle();
    expect(find.text('Замена свечей NGK'), findsOneWidget);
    await tester.tap(find.text('Замена свечей NGK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить запись'));
    await tester.pumpAndSettle();
    expect(find.text('Замена свечей NGK'), findsNothing);
  });
}
