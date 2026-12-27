import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Интерактивный гид-онбординг по подключению адаптера OBD-II (BLE / USB) к автомобилю VAG.
class OnboardingGuideDialog extends StatefulWidget {
  const OnboardingGuideDialog({
    super.key,
    required this.onOpenAdapterPicker,
  });

  static const String prefSeenKey = 'zhora_onboarding_seen_v3';

  final VoidCallback onOpenAdapterPicker;

  static Future<bool> shouldShowAutomatically() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return !(prefs.getBool(prefSeenKey) ?? false);
    } catch (_) {
      return false;
    }
  }

  static Future<void> markSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefSeenKey, true);
    } catch (_) {}
  }

  @override
  State<OnboardingGuideDialog> createState() => _OnboardingGuideDialogState();
}

class _OnboardingGuideDialogState extends State<OnboardingGuideDialog> {
  int _step = 0;
  bool _dontShowAgain = true;

  static const _steps = [
    (
      icon: Icons.power_outlined,
      title: '1. Подключите адаптер в разъём OBD-II',
      body: 'Найдите 16-контактный диагностический разъём под рулём слева (обычно фиолетового цвета у VW/Skoda/Audi). '
          'Для стабильной работы VAG UDS рекомендуем Vgate vLinker MC+/FD+ (BLE), OBDLink CX или проводной vLinker FS (USB на Windows).',
      tip: 'Дешёвые ELM327 v2.1 часто режут длинные ISO-TP пакеты VAG — выбирайте адаптеры на чипах STN или PIC18F25K80.',
    ),
    (
      icon: Icons.key_outlined,
      title: '2. Включите зажигание (можно без пуска ДВС)',
      body: 'Поверните ключ в положение зажигания или нажмите кнопку Start/Stop без педали тормоза — все 10 блоков управления '
          '(Двигатель, DSG, ABS, Приборка, BCM, Gateway, Haldex) проснутся на шине CAN 500 кбит/с.',
      tip: 'Если планируете делать кодирование через Time Machine — следите, чтобы напряжение АКБ было не ниже 12.2V.',
    ),
    (
      icon: Icons.bluetooth_connected,
      title: '3. Выберите адаптер или изучите Демо-режим',
      body: 'Нажмите на значок Bluetooth/USB в правом верхнем углу для подключения к реальной машине. '
          'А без машины всегда доступен встроенный эмулятор с 6 автомобилями VAG и честным многопакетным протоколом UDS.',
      tip: 'Приложение поддерживает тёмную гаражную тему и светлую дневную тему для чтения на ярком солнце.',
    ),
  ];

  Future<void> _close({bool openPicker = false}) async {
    if (_dontShowAgain) {
      await OnboardingGuideDialog.markSeen();
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (openPicker) {
      widget.onOpenAdapterPicker();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = _steps[_step];
    final isLast = _step == _steps.length - 1;

    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/images/app_icon.png',
                width: 68,
                height: 68,
                errorBuilder: (_, _, _) => Icon(Icons.radar, size: 54, color: cs.primary),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Добро пожаловать в «Жору Диагноста»',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 14),
            // Индикатор шагов
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_steps.length, (i) {
                final active = i == _step;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: active ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? cs.primary : cs.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(current.icon, color: cs.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          current.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    current.body,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_outline, size: 16, color: cs.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            current.tip,
                            style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: 0.85)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _dontShowAgain,
              onChanged: (v) => setState(() => _dontShowAgain = v ?? true),
              title: const Text('Больше не показывать при запуске', style: TextStyle(fontSize: 12.5)),
            ),
            ],
          ),
        ),
      ),
      actions: [
        if (_step > 0)
          TextButton(
            onPressed: () => setState(() => _step--),
            child: const Text('Назад'),
          )
        else
          TextButton(
            onPressed: () => _close(),
            child: const Text('Пропустить'),
          ),
        if (!isLast)
          FilledButton(
            onPressed: () => setState(() => _step++),
            child: const Text('Далее'),
          )
        else ...[
          OutlinedButton(
            onPressed: () => _close(openPicker: true),
            child: const Text('Выбрать адаптер'),
          ),
          FilledButton(
            onPressed: () => _close(),
            child: const Text('Начать работу'),
          ),
        ],
      ],
    );
  }
}
