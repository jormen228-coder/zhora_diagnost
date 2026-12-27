import 'package:material_ui/material_ui.dart';

import '../models/vehicle_snapshot.dart';
import '../protocol/elm327_adapter.dart';
import '../protocol/vag_uds_client.dart';
import '../services/coding_time_machine.dart';
import '../services/pre_purchase_inspector.dart';
import '../services/root_cause_analyzer.dart';
import '../services/snapshot_repository.dart';
import '../transport/mock_vag_transport.dart';
import 'widgets/buyer_check_tab.dart';
import 'widgets/health_diary_tab.dart';
import 'widgets/scan_tab.dart';
import 'widgets/time_machine_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final MockVagTransport _transport;
  late final Elm327Adapter _adapter;
  late final VagUdsClient _udsClient;
  final SnapshotRepository _repository = SnapshotRepository();
  final RootCauseAnalyzer _rootCauseAnalyzer = RootCauseAnalyzer();
  final PrePurchaseInspector _buyerInspector = PrePurchaseInspector();
  final CodingTimeMachine _timeMachine = CodingTimeMachine();

  int _selectedTab = 0;
  bool _isBusy = false;
  double _scanProgress = 0;
  String _statusMessage = 'Готов к диагностике (Демо-режим VAG)';
  VehicleSnapshot? _currentSnapshot;

  @override
  void initState() {
    super.initState();
    _transport = MockVagTransport(scenario: MockVagScenario.rolledBackTiguan);
    _adapter = Elm327Adapter(_transport);
    _udsClient = VagUdsClient(_adapter);
    // Сразу выполняем первый Auto-Scan при старте, чтобы пользователь видел живые данные
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAutoScan(note: 'Первичное сканирование'));
  }

  Future<void> _switchScenario(MockVagScenario scenario) async {
    if (_isBusy) return;
    setState(() {
      _transport.clearLogs();
      _transport.setScenario(scenario);
    });
    await _runAutoScan(note: 'Сканирование: ${scenario.title}');
  }

  Future<void> _runAutoScan({String? note}) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _scanProgress = 0.05;
      _statusMessage = 'Подключение к адаптеру...';
    });

    try {
      final snapshot = await _udsClient.runAutoScan(
        vehicleLabel: _transport.scenario.title,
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
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
    await _runAutoScan(note: 'Контрольный скан после сброса ошибок');
  }

  Future<void> _writeClusterCoding({
    required String newCodingHex,
    required String note,
  }) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _statusMessage = 'Запись кодировки в Блок 17 (UDS 2E 06 00)...';
    });
    var ok = false;
    try {
      ok = await _udsClient.writeLongCoding(
        ecuAddress: '17',
        codingHex: newCodingHex,
      );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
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

  void _openUdsConsole() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B1017),
      builder: (ctx) {
        final logs = _transport.logs.reversed.toList();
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
        onApplyCoding: _writeClusterCoding,
      ),
    ];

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
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Жора Диагност',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Text(
                  'VAG UDS • BLE / Эмулятор',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ),
          ],
        ),
        actions: [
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
                          value: _transport.scenario,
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
      body: Column(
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
                  color: _isBusy ? const Color(0xFF38BDF8) : const Color(0xFF4ADE80),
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
                constraints: const BoxConstraints(maxWidth: 1020),
                child: pages[_selectedTab],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (i) => setState(() => _selectedTab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.troubleshoot_outlined),
            selectedIcon: Icon(Icons.troubleshoot),
            label: 'Скан и причины',
          ),
          NavigationDestination(
            icon: Icon(Icons.verified_user_outlined),
            selectedIcon: Icon(Icons.verified_user),
            label: 'Подборщик',
          ),
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            selectedIcon: Icon(Icons.monitor_heart),
            label: 'Здоровье',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'Time Machine',
          ),
        ],
      ),
    );
  }
}
