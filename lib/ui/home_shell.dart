import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/ecu_module.dart';
import '../models/vehicle_snapshot.dart';
import '../protocol/elm327_adapter.dart';
import '../protocol/vag_uds_client.dart';
import '../services/cloud_backend_service.dart';
import '../services/coding_safety_guard.dart';
import '../services/coding_time_machine.dart';
import '../services/crash_guard.dart';
import '../services/garage_repository.dart';
import '../services/live_data_service.dart';
import '../services/pre_purchase_inspector.dart';
import '../services/root_cause_analyzer.dart';
import '../services/snapshot_repository.dart';
import '../transport/adapter_transport.dart';
import '../transport/mock_vag_transport.dart';
import '../transport/serial_transport.dart';
import 'app_theme.dart';
import 'widgets/account_security_sheet.dart';
import 'widgets/apple_components.dart';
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
    this.cloudService,
  });

  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final CloudBackendService? cloudService;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final MockVagTransport _mockTransport;
  late final CloudBackendService _cloudService;
  late final bool _ownsCloudService;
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
  String _busyText = '';
  VehicleSnapshot? _currentSnapshot;

  AdapterTransport get _activeTransport => _hardwareTransport ?? _mockTransport;
  bool get _isUsingHardware => _hardwareTransport != null;

  static String _shortScenarioName(MockVagScenario s) {
    return switch (s) {
      MockVagScenario.rolledBackTiguan => 'VW Tiguan 2.0 TSI • Скрутка',
      MockVagScenario.weakBatteryOctavia => 'Skoda Octavia A7 • АКБ',
      MockVagScenario.cleanAudiA4 => 'Audi A4 B9 • Чистый',
      MockVagScenario.passatDieselDpf => 'VW Passat B8 2.0 TDI • DPF',
      MockVagScenario.golfGtiBoostLeak => 'VW Golf 7 GTI • Турбина',
      MockVagScenario.rapidMisfirePcv => 'Skoda Rapid 1.6 • Пропуски',
    };
  }

  @override
  void initState() {
    super.initState();
    _ownsCloudService = widget.cloudService == null;
    _cloudService = widget.cloudService ?? CloudBackendService();
    _mockTransport = MockVagTransport(scenario: MockVagScenario.rolledBackTiguan);
    _adapter = Elm327Adapter(_mockTransport);
    _udsClient = VagUdsClient(_adapter);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await CrashGuard.instance.load();
      await _cloudService.loadSession();
      CrashGuard.instance.setRemoteReporter((entry) async {
        await _cloudService.uploadCrashReport(entry);
      });
      await _repository.loadFromStorage();
      await _garageRepository.load();
      await _runAutoScan(note: 'Первичное сканирование');
      if (_cloudService.isSignedIn) {
        _syncCloudQuietly();
      }
    });
  }

  @override
  void dispose() {
    _liveDataService.dispose();
    if (_ownsCloudService) {
      _cloudService.dispose();
    }
    super.dispose();
  }

  Future<bool> _syncCloudQuietly() async {
    if (!_cloudService.isSignedIn) return false;
    final ok = await _cloudService.syncAll(
      garage: _garageRepository,
      snapshots: _repository,
      crashGuard: CrashGuard.instance,
    );
    if (mounted) setState(() {});
    return ok;
  }

  void _openAccountSecuritySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.of(context).bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AccountSecuritySheet(
        cloud: _cloudService,
        crashGuard: CrashGuard.instance,
        onSyncNow: _syncCloudQuietly,
        onStateChanged: () {
          if (mounted) setState(() {});
        },
      ),
    );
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
    await _runAutoScan(note: _shortScenarioName(scenario));
  }

  Future<void> _runAutoScan({String? note}) async {
    if (_isBusy) return;
    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _scanProgress = 0.05;
      _busyText = 'Подключение…';
    });

    try {
      final label = _isUsingHardware
          ? _activeTransport.name
          : _shortScenarioName(_mockTransport.scenario);
      final snapshot = await _udsClient.runAutoScan(
        vehicleLabel: label,
        note: note ?? 'Сканирование',
        onProgress: (index, total, message) {
          if (!mounted) return;
          setState(() {
            _scanProgress = total == 0 ? 0 : index / total;
            _busyText = 'Опрос блоков $index/$total…';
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
      setState(() => _currentSnapshot = snapshot);
      if (_cloudService.isSignedIn) {
        _syncCloudQuietly();
      }
    } catch (e, st) {
      CrashGuard.instance.recordError(e, st, contextLabel: 'auto_scan');
      if (!mounted) return;
      showAppleSnackBar(context, 'Ошибка: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _scanProgress = 0;
          _busyText = '';
        });
      }
    }
  }

  Future<void> _clearAllDtcs() async {
    if (_isBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сбросить ошибки ЭБУ?'),
        content: const Text(
          'Память ошибок во всех доступных блоках будет очищена, '
          'а счётчик пробега с момента сброса обнулится.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _busyText = 'Сброс ошибок…';
    });
    try {
      final cleared = await _udsClient.clearAllDtcs();
      if (!mounted) return;
      showAppleSnackBar(context, 'Ошибки сброшены ($cleared блоков)');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    await _runAutoScan(note: 'После сброса ошибок');
  }

  Future<void> _writeCoding({
    required String ecuAddress,
    required String newCodingHex,
    required String note,
  }) async {
    if (_isBusy) return;
    final currentSnap = _currentSnapshot;
    if (currentSnap != null) {
      final safety = CodingSafetyGuard.evaluateWrite(
        currentSnapshot: currentSnap,
        history: _repository.historyForVin(currentSnap.vin),
        ecuAddress: ecuAddress,
        newCodingHex: newCodingHex,
        isHardwareAdapter: _isUsingHardware,
      );
      if (safety.isBlocked) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Защита ЭБУ: запись отменена'),
            content: Text(safety.message),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Понятно'),
              ),
            ],
          ),
        );
        return;
      }
    }

    _liveDataService.stopStreaming();
    setState(() {
      _isBusy = true;
      _busyText = 'Запись кодировки…';
    });
    var ok = false;
    try {
      ok = await _udsClient.writeLongCoding(
        ecuAddress: ecuAddress,
        codingHex: newCodingHex,
      );
    } catch (e, st) {
      CrashGuard.instance.recordError(e, st, contextLabel: 'write_coding');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }

    if (!mounted) return;
    if (ok) {
      showAppleSnackBar(context, 'Сохранено: $note');
      await _runAutoScan(note: note);
    } else {
      showAppleSnackBar(context, 'Блок отклонил запись');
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

  void _toggleLiveRecord() {
    if (_isBusy) return;
    if (!_liveDataService.isStreaming) {
      _liveDataService.startStreaming(
        client: _udsClient,
        recordImmediately: true,
        onUpdate: () {
          if (mounted) setState(() {});
        },
      );
      setState(() {});
      return;
    }
    setState(() => _liveDataService.toggleRecording());
  }

  Future<void> _disconnectHardwareToEmulator() async {
    await _switchScenario(_mockTransport.scenario);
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
    var hasScannedBle = false;
    var scanningCom = SerialPortHelper.isSupported;
    var hasScannedCom = false;
    var comInitTriggered = false;
    String? scanError;
    List<DiscoveredBleAdapter> bleDevices = const [];
    List<DiscoveredSerialPort> comPorts = const [];
    var selectedBaud = 115200;

    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.of(context).bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final p = AppPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            if (SerialPortHelper.isSupported && !comInitTriggered) {
              comInitTriggered = true;
              SerialPortHelper.listAvailablePorts().then((ports) {
                if (!ctx.mounted) return;
                setSheetState(() {
                  comPorts = ports;
                  hasScannedCom = true;
                  scanningCom = false;
                });
              });
            }
            return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Адаптер OBD-II',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppleGroupedCard(
                    children: [
                      ListTile(
                        leading: Icon(Icons.memory, color: !_isUsingHardware ? p.ok : p.textFaint),
                        title: const Text('Эмулятор VAG'),
                        subtitle: Text('6 авто • ISO-TP / UDS', style: TextStyle(fontSize: 12.5, color: p.textMuted)),
                        trailing: !_isUsingHardware
                            ? AppleStatusPill(label: 'Активен', color: p.ok)
                            : TextButton(
                                onPressed: () async {
                                  Navigator.of(ctx).pop();
                                  await _switchScenario(_mockTransport.scenario);
                                },
                                child: const Text('Выбрать'),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Bluetooth LE',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              kIsWeb
                                  ? 'Vgate vLinker / OBDLink (Chrome Web Bluetooth)'
                                  : 'Vgate vLinker MC+/FD+ / OBDLink CX',
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: scanningBle
                            ? null
                            : () async {
                                setSheetState(() {
                                  scanningBle = true;
                                  scanError = null;
                                });
                                try {
                                  final found = await BleAdapterTransport.scanAdapters();
                                  if (!ctx.mounted) return;
                                  setSheetState(() {
                                    bleDevices = found;
                                    hasScannedBle = true;
                                  });
                                } catch (e) {
                                  if (!ctx.mounted) return;
                                  final raw = e.toString().replaceFirst('Bad state: ', '');
                                  setSheetState(() {
                                    scanError = raw;
                                    hasScannedBle = true;
                                  });
                                } finally {
                                  if (ctx.mounted) {
                                    setSheetState(() => scanningBle = false);
                                  }
                                }
                              },
                        child: Text(scanningBle ? 'Поиск…' : 'Найти BLE'),
                      ),
                    ],
                  ),
                  if (scanError != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.warning.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(scanError!, style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textPrimary)),
                    ),
                  ] else if (hasScannedBle && bleDevices.isEmpty && !scanningBle) ...[
                    const SizedBox(height: 8),
                    Text(
                      'BLE-адаптеры не найдены. Убедитесь, что адаптер вставлен в разъём OBD-II, зажигание включено, а Bluetooth активен.',
                      style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textMuted),
                    ),
                  ],
                  if (bleDevices.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    AppleGroupedCard(
                      children: bleDevices.take(5).map((d) {
                        return ListTile(
                          leading: Icon(
                            d.looksLikeObd ? Icons.bluetooth_connected : Icons.bluetooth,
                            color: d.looksLikeObd ? p.accent : p.textFaint,
                          ),
                          title: Text(d.name),
                          subtitle: Text('RSSI: ${d.rssi ?? "?"} dBm', style: TextStyle(fontSize: 12, color: p.textMuted)),
                          trailing: TextButton(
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
                              await _runAutoScan(note: d.name);
                            },
                            child: const Text('Подключить'),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('USB / COM (Windows)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            Text(
                              SerialPortHelper.isSupported
                                  ? 'ELM327 USB / vLinker FS'
                                  : 'Доступно в Windows-версии',
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                            ),
                          ],
                        ),
                      ),
                      if (SerialPortHelper.isSupported)
                        OutlinedButton(
                          onPressed: scanningCom
                              ? null
                              : () async {
                                  setSheetState(() => scanningCom = true);
                                  final ports = await SerialPortHelper.listAvailablePorts();
                                  if (!ctx.mounted) return;
                                  setSheetState(() {
                                    comPorts = ports;
                                    hasScannedCom = true;
                                    scanningCom = false;
                                  });
                                },
                          child: Text(scanningCom ? 'Поиск…' : 'Обновить'),
                        ),
                    ],
                  ),
                  if (SerialPortHelper.isSupported) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [38400, 115200, 500000].map((baud) {
                        return ChoiceChip(
                          label: Text('$baud'),
                          selected: selectedBaud == baud,
                          onSelected: (_) => setSheetState(() => selectedBaud = baud),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    if (comPorts.isNotEmpty)
                      AppleGroupedCard(
                        children: comPorts.map((port) {
                          return ListTile(
                            leading: Icon(Icons.usb, color: p.accent),
                            title: Text(port.portName),
                            trailing: TextButton(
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
                                await _runAutoScan(note: port.portName);
                              },
                              child: const Text('Подключить'),
                            ),
                          );
                        }).toList(),
                      )
                    else if (hasScannedCom)
                      Text(
                        'COM-порты не найдены. Подключите USB-адаптер и нажмите «Обновить».',
                        style: TextStyle(fontSize: 12.5, color: p.textMuted),
                      ),
                  ],
                ],
              ),
            ),
          );
          },
        );
      },
    );
  }

  void _openUdsConsole() {
    final p = AppPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _UdsConsoleSheet(
        transport: _activeTransport,
        udsClient: _udsClient,
        onShowMessage: (msg) {
          if (!mounted) return;
          showAppleSnackBar(context, msg);
        },
      ),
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
        onRescan: () => _runAutoScan(note: 'Повторный скан'),
        onClearDtcs: _clearAllDtcs,
      ),
      LiveDataTab(
        snapshot: snapshot,
        liveService: _liveDataService,
        onToggleStream: _toggleLiveStream,
        onToggleRecord: _toggleLiveRecord,
        onClearBuffer: () {
          setState(() => _liveDataService.clearBuffer());
        },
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
        onGarageChanged: () {
          setState(() {});
          if (_cloudService.isSignedIn) {
            _syncCloudQuietly();
          }
        },
        onServiceLogDeleted: (logId) {
          if (_cloudService.isSignedIn) {
            _cloudService.deleteServiceLogRemote(logId);
          }
        },
      ),
    ];

    const navItems = [
      (Icons.radar_outlined, Icons.radar, 'Скан'),
      (Icons.speed_outlined, Icons.speed, 'Датчики'),
      (Icons.verified_user_outlined, Icons.verified_user, 'Подбор'),
      (Icons.favorite_border, Icons.favorite, 'Здоровье'),
      (Icons.tune_outlined, Icons.tune, 'Кодинг'),
      (Icons.directions_car_outlined, Icons.directions_car, 'Гараж'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        final compact = constraints.maxWidth < 500;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 14,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 28,
                    height: 28,
                    errorBuilder: (_, _, _) => Icon(Icons.radar, color: p.accent, size: 22),
                  ),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    'Жора Диагност',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                  ),
                ),
              ],
            ),
            actions: [
              Tooltip(
                message: isDark ? 'Светлая тема' : 'Тёмная тема',
                child: IconButton(
                  onPressed: widget.onToggleTheme,
                  icon: Icon(
                    isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                    size: 20,
                  ),
                ),
              ),
              if (!compact) ...[
                Tooltip(
                  message: 'Аккаунт и защита',
                  child: IconButton(
                    onPressed: _openAccountSecuritySheet,
                    icon: Icon(
                      _cloudService.isSignedIn ? Icons.cloud_done_outlined : Icons.shield_outlined,
                      size: 20,
                      color: _cloudService.syncState == CloudSyncState.offlineFallback
                          ? p.warning
                          : _cloudService.isSignedIn
                              ? p.ok
                              : null,
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Гид подключения',
                  child: IconButton(
                    onPressed: _openOnboardingGuide,
                    icon: const Icon(Icons.help_outline, size: 20),
                  ),
                ),
                Tooltip(
                  message: 'Адаптер BLE / USB',
                  child: IconButton(
                    onPressed: _openAdapterPicker,
                    icon: Icon(
                      Icons.bluetooth,
                      size: 20,
                      color: _isUsingHardware ? p.ok : p.accent,
                    ),
                  ),
                ),
                Tooltip(
                  message: 'Консоль HEX',
                  child: IconButton(
                    onPressed: _openUdsConsole,
                    icon: const Icon(Icons.terminal, size: 20),
                  ),
                ),
              ] else
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz, size: 22),
                  onSelected: (value) {
                    if (value == 'account') _openAccountSecuritySheet();
                    if (value == 'adapter') _openAdapterPicker();
                    if (value == 'guide') _openOnboardingGuide();
                    if (value == 'console') _openUdsConsole();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'account', child: Text('Аккаунт и защита')),
                    PopupMenuItem(value: 'adapter', child: Text('Адаптер BLE / USB')),
                    PopupMenuItem(value: 'guide', child: Text('Гид подключения')),
                    PopupMenuItem(value: 'console', child: Text('Консоль UDS / HEX')),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12, left: 2),
                child: FilledButton(
                  onPressed: _isBusy ? null : () => _runAutoScan(),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 32),
                  ),
                  child: _isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Скан', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(_isBusy ? 52 : 48),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: p.bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: _isUsingHardware
                          ? Row(
                              children: [
                                Icon(Icons.bluetooth_connected, size: 16, color: p.ok),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _activeTransport.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _isBusy ? null : _disconnectHardwareToEmulator,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    minimumSize: const Size(0, 28),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Эмулятор', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Icon(Icons.directions_car_outlined, size: 16, color: p.textFaint),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<MockVagScenario>(
                                      value: _mockTransport.scenario,
                                      isExpanded: true,
                                      isDense: true,
                                      dropdownColor: p.card,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: p.textPrimary,
                                      ),
                                      items: MockVagScenario.values
                                          .map(
                                            (s) => DropdownMenuItem(
                                              value: s,
                                              child: Text(
                                                _shortScenarioName(s),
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
                                if (_isBusy && _busyText.isNotEmpty)
                                  Text(_busyText, style: TextStyle(fontSize: 11.5, color: p.accent)),
                              ],
                            ),
                    ),
                  ),
                  if (_isBusy)
                    LinearProgressIndicator(
                      value: _scanProgress > 0 ? _scanProgress : null,
                      minHeight: 2,
                      color: p.accent,
                      backgroundColor: Colors.transparent,
                    )
                  else
                    Divider(height: 0.6, thickness: 0.6, color: p.separator),
                ],
              ),
            ),
          ),
          body: Row(
            children: [
              if (wide) ...[
                NavigationRail(
                  backgroundColor: p.barBg,
                  selectedIndex: _selectedTab,
                  labelType: NavigationRailLabelType.all,
                  indicatorColor: p.accent.withValues(alpha: 0.12),
                  selectedIconTheme: IconThemeData(color: p.accent),
                  selectedLabelTextStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                  unselectedLabelTextStyle: TextStyle(fontSize: 11.5, color: p.textMuted),
                  onDestinationSelected: (i) => setState(() => _selectedTab = i),
                  destinations: navItems
                      .map(
                        (e) => NavigationRailDestination(
                          icon: Icon(e.$1, size: 22),
                          selectedIcon: Icon(e.$2, size: 22),
                          label: Text(e.$3),
                        ),
                      )
                      .toList(),
                ),
                VerticalDivider(width: 0.6, thickness: 0.6, color: p.separator),
              ],
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: pages[_selectedTab],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : Container(
                  color: p.barBg,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Divider(height: 0.6, thickness: 0.6, color: p.separator),
                        NavigationBar(
                          height: 62,
                          selectedIndex: _selectedTab,
                          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                          onDestinationSelected: (i) => setState(() => _selectedTab = i),
                          destinations: navItems
                              .map(
                                (e) => NavigationDestination(
                                  icon: Icon(e.$1, size: 21),
                                  selectedIcon: Icon(e.$2, size: 21, color: p.accent),
                                  label: e.$3,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _UdsConsoleSheet extends StatefulWidget {
  const _UdsConsoleSheet({
    required this.transport,
    required this.udsClient,
    required this.onShowMessage,
  });

  final AdapterTransport transport;
  final VagUdsClient udsClient;
  final ValueChanged<String> onShowMessage;

  @override
  State<_UdsConsoleSheet> createState() => _UdsConsoleSheetState();
}

class _UdsConsoleSheetState extends State<_UdsConsoleSheet> {
  final TextEditingController _cmdCtrl = TextEditingController(text: '22 F1 90');
  String _selectedEcu = '01';
  bool _sending = false;

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final logs = widget.transport.logs.reversed.toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (_, controller) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Консоль UDS / HEX',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text('${logs.length}', style: TextStyle(color: p.textFaint, fontSize: 13)),
                  IconButton(
                    tooltip: 'Копировать лог',
                    icon: const Icon(Icons.copy_outlined, size: 19),
                    onPressed: logs.isEmpty
                        ? null
                        : () async {
                            final dump = widget.transport.logs
                                .map((e) => '${e.timestamp.toIso8601String().substring(11, 23)} ${e.direction}: ${e.payload}')
                                .join('\n');
                            try {
                              await Clipboard.setData(ClipboardData(text: dump));
                            } catch (_) {}
                            widget.onShowMessage('Лог UDS скопирован');
                          },
                  ),
                  IconButton(
                    tooltip: 'Очистить лог',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: logs.isEmpty
                        ? null
                        : () {
                            widget.transport.clearLogs();
                            setState(() {});
                          },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedEcu,
                        isDense: true,
                        dropdownColor: p.card,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                        items: VagEcuCatalog.standardModules
                            .map((m) => DropdownMenuItem(value: m.address, child: Text(m.address)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedEcu = v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _cmdCtrl,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '22 F1 90',
                        filled: true,
                        fillColor: p.bg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sending
                        ? null
                        : () async {
                            final rawCmd = _cmdCtrl.text.trim();
                            if (rawCmd.isEmpty) return;
                            setState(() => _sending = true);
                            try {
                              await widget.udsClient.sendRawUdsCommand(
                                ecuAddress: _selectedEcu,
                                hexCommand: rawCmd,
                              );
                            } catch (_) {} finally {
                              if (mounted) setState(() => _sending = false);
                            }
                          },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      minimumSize: const Size(0, 40),
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Отпр.'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: logs.isEmpty
                  ? Center(
                      child: Text('Журнал пуст', style: TextStyle(color: p.textFaint, fontSize: 13)),
                    )
                  : ListView.builder(
                      controller: controller,
                      padding: const EdgeInsets.all(14),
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
                                width: 30,
                                child: Text(
                                  item.direction,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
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
      ),
    );
  }
}
