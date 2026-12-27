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
import 'widgets/buyer_check_tab.dart';
import 'widgets/garage_tab.dart';
import 'widgets/health_diary_tab.dart';
import 'widgets/live_data_tab.dart';
import 'widgets/scan_tab.dart';
import 'widgets/time_machine_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final MockVagTransport _mockTransport;
  AdapterTransport? _bleTransport;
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
  String _statusMessage = 'Готов к диагностике (Эмулятор VAG)';
  VehicleSnapshot? _currentSnapshot;

  AdapterTransport get _activeTransport => _bleTransport ?? _mockTransport;
  bool get _isUsingBle => _bleTransport != null;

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
    if (_bleTransport != null) {
      await _bleTransport!.disconnect();
      _bleTransport = null;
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
      final label = _isUsingBle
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
      _statusMessage = 'Запись кодировки в Блок $ecuAddress (UDS 2E 06 00)...';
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
        SnackBar(content: Text('Кодировка записана: $note')),
      );
      await _runAutoScan(note: note);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Блок отклонил запись кодировки')),
      );
    }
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

  Future<void> _openAdapterPicker() async {
    var scanning = false;
    String? scanError;
    List<DiscoveredBleAdapter> devices = const [];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121822),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.bluetooth_searching, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Выбор OBD-II адаптера (BLE / Эмулятор)',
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
                    color: !_isUsingBle ? const Color(0xFF4ADE80) : Colors.white54,
                  ),
                  title: const Text('Встроенный эмулятор VAG (6 автомобилей)'),
                  subtitle: const Text('Работает без адаптера • Реальные UDS HEX-команды'),
                  trailing: !_isUsingBle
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
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Реальные BLE-адаптеры (Vgate vLinker / OBDLink CX)',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: scanning
                        ? null
                        : () async {
                            setSheetState(() {
                              scanning = true;
                              scanError = null;
                            });
                            try {
                              final found = await BleAdapterTransport.scanAdapters();
                              setSheetState(() => devices = found);
                            } catch (e) {
                              setSheetState(() => scanError = e.toString());
                            } finally {
                              setSheetState(() => scanning = false);
                            }
                          },
                    icon: scanning
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search, size: 18),
                    label: Text(scanning ? 'Поиск...' : 'Искать BLE'),
                  ),
                ],
              ),
              if (scanError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Bluetooth недоступен в этом браузере/ОС: $scanError',
                  style: const TextStyle(fontSize: 12, color: Color(0xFFFBBF24)),
                ),
              ],
              if (devices.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...devices.take(5).map(
                  (d) => ListTile(
                    dense: true,
                    leading: Icon(
                      d.looksLikeObd ? Icons.bluetooth_connected : Icons.bluetooth,
                      color: d.looksLikeObd ? const Color(0xFF38BDF8) : Colors.white54,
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
                          _bleTransport = ble;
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
            ],
          ),
        ),
      ),
    );
  }

  void _openUdsConsole() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1017),
      builder: (ctx) {
        final logs = _activeTransport.logs.reversed.toList();
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.92,
          builder: (_, controller) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.terminal, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Живой лог ELM327 / UDS (HEX)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${logs.length} пакетов',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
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
                      padding: const EdgeInsets.symmetric(vertical: 2),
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
                                color: isTx
                                    ? const Color(0xFF38BDF8)
                                    : const Color(0xFF4ADE80),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.payload,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: Colors.white70,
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
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.radar, color: Color(0xFF38BDF8), size: 20),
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
                      _isUsingBle ? 'VAG UDS • Реальный BLE' : 'VAG UDS • BLE / Эмулятор',
                      style: const TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              Tooltip(
                message: 'Выбрать BLE-адаптер или Эмулятор',
                child: IconButton(
                  onPressed: _openAdapterPicker,
                  icon: Icon(
                    Icons.bluetooth,
                    color: _isUsingBle ? const Color(0xFF4ADE80) : const Color(0xFF38BDF8),
                  ),
                ),
              ),
              Tooltip(
                message: 'Открыть HEX-консоль адаптера',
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
                        const Icon(Icons.directions_car, size: 18, color: Colors.white60),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<MockVagScenario>(
                              value: _mockTransport.scenario,
                              isExpanded: true,
                              dropdownColor: const Color(0xFF1A2332),
                              style: const TextStyle(fontSize: 13, color: Colors.white),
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
                  backgroundColor: const Color(0xFF121822),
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
                      color: const Color(0xFF111824),
                      child: Row(
                        children: [
                          Icon(
                            _isBusy ? Icons.sync : Icons.check_circle_outline,
                            size: 14,
                            color: _isBusy
                                ? const Color(0xFF38BDF8)
                                : const Color(0xFF4ADE80),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusMessage,
                              style: const TextStyle(fontSize: 12, color: Colors.white70),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (snapshot != null)
                            Text(
                              'VIN: ${snapshot.vin}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: Colors.white54,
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
