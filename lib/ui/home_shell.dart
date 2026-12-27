import 'package:material_ui/material_ui.dart';

import '../models/vehicle_snapshot.dart';
import '../protocol/elm327_adapter.dart';
import '../protocol/vag_uds_client.dart';
import '../services/coding_time_machine.dart';
import '../services/garage_repository.dart';
import '../services/live_data_service.dart';
import '../services/pre_purchase_inspector.dart';
import '../services/root_cause_analyzer.dart';
import '../services/snapshot_repository.dart';
import '../transport/adapter_transport.dart';
import '../transport/mock_vag_transport.dart';
import '../transport/serial_transport.dart';
import 'app_theme.dart';
import 'widgets/buyer_check_tab.dart';
import 'widgets/garage_tab.dart';
import 'widgets/health_diary_tab.dart';
import 'widgets/live_data_tab.dart';
import 'widgets/onboarding_guide_dialog.dart';
import 'widgets/scan_tab.dart';
import 'widgets/time_machine_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.themeMode,
    required this.onToggleTheme,
  });

  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final MockVagTransport _mockTransport;
  AdapterTransport? _hardwareTransport;
  late Elm327Adapter _adapter;
  late VagUdsClient _udsClient;

  final SnapshotRepository _repository = SnapshotRepository();
  final GarageRepository _garageRepository = GarageRepository();
  final RootCauseAnalyzer _rootCauseAnalyzer = RootCauseAnalyzer();
  final PrePurchaseInspector _buyerInspector = PrePurchaseInspector();
  final CodingTimeMachine _timeMachine = CodingTimeMachine();
  final LiveDataService _liveDataService = LiveDataService();

  int _selectedTab = 0;
  bool _isBusy = false;
  double _scanProgress = 0;
  String _statusMessage = 'Готов к диагностике (Эмулятор VAG • ISO-TP)';
  VehicleSnapshot? _currentSnapshot;

  AdapterTransport get _activeTransport => _hardwareTransport ?? _mockTransport;
  bool get _isUsingHardware => _hardwareTransport != null;

  @override
  void initState() {
    super.initState();
    _mockTransport = MockVagTransport(scenario: MockVagScenario.rolledBackTiguan);
    _adapter = Elm327Adapter(_mockTransport);
    _udsClient = VagUdsClient(_adapter);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _repository.loadFromStorage();
      await _garageRepository.load();
      await _runAutoScan(note: 'Первичное сканирование');
    });
  }

  @override
  void dispose() {
    _liveDataService.dispose();
    super.dispose();
  }

  Future<void> _switchScenario(MockVagScenario scenario) async {
    if (_isBusy) return;
    _liveDataService.stopStreaming();
    _liveDataService.clearBuffer();
    if (_hardwareTransport != null) {
      await _hardwareTransport!.disconnect();
      _hardwareTransport = null;
      _adapter = Elm327Adapter(_mockTransport);
      _udsClient = VagUdsClient(_adapter);
    }
    setState(() {
      _mockTransport.clearLogs();
      _mockTransport.setScenario(scenario);
    });
    await _runAutoScan(note: 'Сканирование: ${scenario.title}');
  }

  Future<void> _runAutoScan({String? note}) async {
    if (_isBusy) return;
    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _scanProgress = 0.05;
      _statusMessage = 'Подключение к адаптеру...';
    });

    try {
      final label = _isUsingHardware
          ? 'Реальный автомобиль VAG (${_activeTransport.name})'
          : _mockTransport.scenario.title;
      final snapshot = await _udsClient.runAutoScan(
        vehicleLabel: label,
        note: note ?? 'Ручное сканирование',
        onProgress: (index, total, message) {
          if (!mounted) return;
          setState(() {
            _scanProgress = total == 0 ? 0 : index / total;
            _statusMessage = message;
          });
        },
      );
      _repository.addSnapshot(snapshot);
      _garageRepository.ensureVehicle(
        vin: snapshot.vin,
        defaultName: snapshot.vehicleLabel,
        currentMileageKm: snapshot.maxMileageKm,
      );
      if (!mounted) return;
      setState(() {
        _currentSnapshot = snapshot;
        _statusMessage = 'Скан завершён • ${snapshot.modules.length} блоков • '
            'Ошибок: ${snapshot.allDtcs.length}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Ошибка сканирования: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _scanProgress = 0;
        });
      }
    }
  }

  Future<void> _clearAllDtcs() async {
    if (_isBusy) return;
    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _statusMessage = 'Отправка UDS 14 FF FF FF во все блоки...';
    });
    try {
      final cleared = await _udsClient.clearAllDtcs();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибки очищены в $cleared блоках. Выполняю контрольный скан...'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    await _runAutoScan(note: 'Контрольный скан после сброса ошибок');
  }

  Future<void> _writeCoding({
    required String ecuAddress,
    required String newCodingHex,
    required String note,
  }) async {
    if (_isBusy) return;
    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _statusMessage = 'Security Access (27) + запись кодировки Блок $ecuAddress (2E 06 00)...';
    });
    var ok = false;
    try {
      ok = await _udsClient.writeLongCoding(
        ecuAddress: ecuAddress,
        codingHex: newCodingHex,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }

    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Кодировка записана (с Security Access): $note')),
      );
      await _runAutoScan(note: note);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Блок отклонил запись кодировки')),
      );
    }
  }

  Future<SecurityAccessResult> _testSecurityAccess(String ecuAddress, String? pin) async {
    return _udsClient.requestSecurityAccess(
      ecuAddress: ecuAddress,
      loginPin: pin,
    );
  }

  void _toggleLiveStream() {
    if (_isBusy) return;
    if (_liveDataService.isStreaming) {
      _liveDataService.stopStreaming();
      setState(() {});
    } else {
      _liveDataService.startStreaming(
        client: _udsClient,
        onUpdate: () {
          if (mounted) setState(() {});
        },
      );
      setState(() {});
    }
  }

  void _openOnboardingGuide() {
    showDialog<void>(
      context: context,
      builder: (_) => OnboardingGuideDialog(
        onOpenAdapterPicker: _openAdapterPicker,
      ),
    );
  }

  Future<void> _openAdapterPicker() async {
    var scanningBle = false;
    var scanningCom = false;
    String? scanError;
    List<DiscoveredBleAdapter> bleDevices = const [];
    List<DiscoveredSerialPort> comPorts = const [];
    var selectedBaud = 115200;

    if (SerialPortHelper.isSupported) {
      comPorts = await SerialPortHelper.listAvailablePorts();
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.of(context).barBg,
      builder: (ctx) {
        final p = AppPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bluetooth_searching, color: p.accent),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Выбор OBD-II адаптера (BLE / USB COM / Эмулятор)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.memory,
                        color: !_isUsingHardware ? p.ok : p.textFaint,
                      ),
                      title: const Text('Встроенный эмулятор VAG (6 автомобилей)'),
                      subtitle: Text(
                        'Многопакетный ISO-TP + Security Access 27 + 7F 78',
                        style: TextStyle(fontSize: 12, color: p.textMuted),
                      ),
                      trailing: !_isUsingHardware
                          ? const Chip(label: Text('Активен', style: TextStyle(fontSize: 11)))
                          : TextButton(
                              onPressed: () async {
                                Navigator.of(ctx).pop();
                                await _switchScenario(_mockTransport.scenario);
                              },
                              child: const Text('Выбрать'),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // --- Секция BLE (Android / iOS / Windows / Web) ---
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Bluetooth LE (Vgate vLinker MC+/FD+, OBDLink CX)',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: scanningBle
                            ? null
                            : () async {
                                setSheetState(() {
                                  scanningBle = true;
                                  scanError = null;
                                });
                                try {
                                  final found = await BleAdapterTransport.scanAdapters();
                                  setSheetState(() => bleDevices = found);
                                } catch (e) {
                                  setSheetState(() => scanError = e.toString());
                                } finally {
                                  setSheetState(() => scanningBle = false);
                                }
                              },
                        icon: scanningBle
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.search, size: 18),
                        label: Text(scanningBle ? 'Поиск...' : 'Искать BLE'),
                      ),
                    ],
                  ),
                  if (scanError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'BLE: $scanError',
                      style: TextStyle(fontSize: 12, color: p.warning),
                    ),
                  ],
                  if (bleDevices.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...bleDevices.take(5).map(
                      (d) => ListTile(
                        dense: true,
                        leading: Icon(
                          d.looksLikeObd ? Icons.bluetooth_connected : Icons.bluetooth,
                          color: d.looksLikeObd ? p.accent : p.textFaint,
                        ),
                        title: Text(d.name),
                        subtitle: Text('${d.deviceId} • RSSI: ${d.rssi ?? "?"} dBm'),
                        trailing: FilledButton(
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            final ble = BleAdapterTransport(
                              deviceId: d.deviceId,
                              deviceName: d.name,
                            );
                            setState(() {
                              _hardwareTransport = ble;
                              _adapter = Elm327Adapter(ble);
                              _udsClient = VagUdsClient(_adapter);
                            });
                            await _runAutoScan(note: 'Подключение к ${d.name}');
                          },
                          child: const Text('Подключить'),
                        ),
                      ),
                    ),
                  ],

                  // --- Секция USB / COM (Windows) ---
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Проводной USB / COM порт (Windows)',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              SerialPortHelper.isSupported
                                  ? 'ELM327 USB / Vgate vLinker FS (115200 или 500000 бод)'
                                  : 'Доступно при запуске десктопной Windows-версии (.exe)',
                              style: TextStyle(fontSize: 11.5, color: p.textMuted),
                            ),
                          ],
                        ),
                      ),
                      if (SerialPortHelper.isSupported)
                        OutlinedButton.icon(
                          onPressed: scanningCom
                              ? null
                              : () async {
                                  setSheetState(() => scanningCom = true);
                                  final ports = await SerialPortHelper.listAvailablePorts();
                                  setSheetState(() {
                                    comPorts = ports;
                                    scanningCom = false;
                                  });
                                },
                          icon: const Icon(Icons.usb, size: 16),
                          label: const Text('Обновить COM'),
                        ),
                    ],
                  ),
                  if (SerialPortHelper.isSupported) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [38400, 115200, 500000].map((baud) {
                        return ChoiceChip(
                          label: Text('$baud бод'),
                          selected: selectedBaud == baud,
                          onSelected: (_) => setSheetState(() => selectedBaud = baud),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 6),
                    if (comPorts.isEmpty)
                      Text(
                        'COM-порты не обнаружены. Подключите USB-адаптер и нажмите «Обновить COM».',
                        style: TextStyle(fontSize: 12, color: p.textMuted),
                      )
                    else
                      ...comPorts.map(
                        (port) => ListTile(
                          dense: true,
                          leading: Icon(Icons.usb, color: p.accent),
                          title: Text(port.portName),
                          subtitle: Text('${port.description ?? "COM"} • $selectedBaud baud'),
                          trailing: FilledButton(
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              final serial = SerialPortHelper.createTransport(
                                portName: port.portName,
                                baudRate: selectedBaud,
                              );
                              setState(() {
                                _hardwareTransport = serial;
                                _adapter = Elm327Adapter(serial);
                                _udsClient = VagUdsClient(_adapter);
                              });
                              await _runAutoScan(note: 'Подключение по ${port.portName}');
                            },
                            child: const Text('Подключить'),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openUdsConsole() {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.codeBg,
      builder: (ctx) {
        final logs = _activeTransport.logs.reversed.toList();
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          builder: (_, controller) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    Icon(Icons.terminal, color: p.accent),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Живой лог ELM327 / ISO-TP / UDS (HEX)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${logs.length} пакетов',
                      style: TextStyle(color: p.textMuted, fontSize: 12),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: controller,
                  padding: const EdgeInsets.all(12),
                  itemCount: logs.length,
                  itemBuilder: (_, index) {
                    final item = logs[index];
                    final isTx = item.direction == 'TX';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text(
                              item.direction,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isTx ? p.accent : p.ok,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.payload,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                                color: p.textPrimary.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final isDark = widget.themeMode == ThemeMode.dark;
    final snapshot = _currentSnapshot;
    final history = snapshot == null
        ? const <VehicleSnapshot>[]
        : _repository.historyForVin(snapshot.vin);

    final pages = [
      ScanTab(
        snapshot: snapshot,
        clusters: snapshot == null ? const [] : _rootCauseAnalyzer.analyze(snapshot),
        isBusy: _isBusy,
        onRescan: () => _runAutoScan(note: 'Повторный Auto-Scan'),
        onClearDtcs: _clearAllDtcs,
      ),
      LiveDataTab(
        snapshot: snapshot,
        liveService: _liveDataService,
        onToggleStream: _toggleLiveStream,
        onToggleRecord: () => setState(() => _liveDataService.toggleRecording()),
      ),
      BuyerCheckTab(
        snapshot: snapshot,
        report: snapshot == null ? null : _buyerInspector.evaluate(snapshot),
      ),
      HealthDiaryTab(
        snapshot: snapshot,
        history: history,
      ),
      TimeMachineTab(
        snapshot: snapshot,
        history: history,
        timeMachine: _timeMachine,
        isBusy: _isBusy,
        onApplyCoding: _writeCoding,
        onTestSecurityAccess: _testSecurityAccess,
      ),
      GarageTab(
        snapshot: snapshot,
        garage: _garageRepository,
        onGarageChanged: () => setState(() {}),
      ),
    ];

    const navItems = [
      (Icons.troubleshoot_outlined, Icons.troubleshoot, 'Скан'),
      (Icons.speed_outlined, Icons.speed, 'Датчики'),
      (Icons.verified_user_outlined, Icons.verified_user, 'Подборщик'),
      (Icons.monitor_heart_outlined, Icons.monitor_heart, 'Здоровье'),
      (Icons.history_outlined, Icons.history, 'Кодировки'),
      (Icons.garage_outlined, Icons.garage, 'Гараж'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 34,
                    height: 34,
                    errorBuilder: (_, _, _) => Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.radar, color: p.accent, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Жора Диагност',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      _isUsingHardware
                          ? 'VAG UDS • ${_activeTransport.name}'
                          : 'VAG UDS • ISO-TP / BLE / USB',
                      style: TextStyle(fontSize: 11, color: p.textMuted),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              Tooltip(
                message: isDark ? 'Включить светлую тему (на солнце)' : 'Включить тёмную гаражную тему',
                child: IconButton(
                  onPressed: widget.onToggleTheme,
                  icon: Icon(isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined),
                ),
              ),
              Tooltip(
                message: 'Гид подключения адаптера',
                child: IconButton(
                  onPressed: _openOnboardingGuide,
                  icon: const Icon(Icons.help_outline),
                ),
              ),
              Tooltip(
                message: 'Выбрать BLE / USB адаптер или Эмулятор',
                child: IconButton(
                  onPressed: _openAdapterPicker,
                  icon: Icon(
                    Icons.bluetooth,
                    color: _isUsingHardware ? p.ok : p.accent,
                  ),
                ),
              ),
              Tooltip(
                message: 'Открыть HEX-консоль (ISO-TP / UDS)',
                child: IconButton(
                  onPressed: _openUdsConsole,
                  icon: const Icon(Icons.terminal),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton.tonalIcon(
                  onPressed: _isBusy ? null : () => _runAutoScan(),
                  icon: _isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 18),
                  label: const Text('Auto-Scan'),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(_isBusy ? 62 : 56),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Icon(Icons.directions_car, size: 18, color: p.textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<MockVagScenario>(
                              value: _mockTransport.scenario,
                              isExpanded: true,
                              dropdownColor: p.card,
                              style: TextStyle(fontSize: 13, color: p.textPrimary),
                              items: MockVagScenario.values
                                  .map(
                                    (s) => DropdownMenuItem(
                                      value: s,
                                      child: Text(
                                        s.title,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _isBusy
                                  ? null
                                  : (v) {
                                      if (v != null) _switchScenario(v);
                                    },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isBusy)
                    LinearProgressIndicator(
                      value: _scanProgress > 0 ? _scanProgress : null,
                      minHeight: 3,
                    ),
                ],
              ),
            ),
          ),
          body: Row(
            children: [
              if (wide)
                NavigationRail(
                  backgroundColor: p.barBg,
                  selectedIndex: _selectedTab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _selectedTab = i),
                  destinations: navItems
                      .map(
                        (e) => NavigationRailDestination(
                          icon: Icon(e.$1),
                          selectedIcon: Icon(e.$2),
                          label: Text(e.$3),
                        ),
                      )
                      .toList(),
                ),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      color: p.statusBarBg,
                      child: Row(
                        children: [
                          Icon(
                            _isBusy ? Icons.sync : Icons.check_circle_outline,
                            size: 14,
                            color: _isBusy ? p.accent : p.ok,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusMessage,
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (snapshot != null)
                            Text(
                              'VIN: ${snapshot.vin}',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: p.textFaint,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1060),
                          child: pages[_selectedTab],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _selectedTab,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (i) => setState(() => _selectedTab = i),
                  destinations: navItems
                      .map(
                        (e) => NavigationDestination(
                          icon: Icon(e.$1, size: 22),
                          selectedIcon: Icon(e.$2, size: 22),
                          label: e.$3,
                        ),
                      )
                      .toList(),
                ),
        );
      },
    );
  }
}
