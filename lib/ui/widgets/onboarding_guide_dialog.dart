import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_theme.dart';

/// Лаконичный 3-шаговый гид подключения адаптера в стиле Apple.
class OnboardingGuideDialog extends StatefulWidget {
  const OnboardingGuideDialog({
    super.key,
    required this.onOpenAdapterPicker,
  });

  static const String prefSeenKey = 'zhora_onboarding_seen_v4';

  final VoidCallback onOpenAdapterPicker;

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

  static const _steps = [
    (
      icon: Icons.power_outlined,
      title: '1. Вставьте адаптер',
      body: 'Подключите Vgate vLinker (BLE/USB) или OBDLink CX в разъём OBD-II под рулём слева.',
    ),
    (
      icon: Icons.key_outlined,
      title: '2. Включите зажигание',
      body: 'Двигатель заводить не обязательно — все блоки VAG ответят на шине CAN сразу.',
    ),
    (
      icon: Icons.bluetooth_connected,
      title: '3. Подключитесь',
      body: 'Нажмите иконку Bluetooth в шапке или используйте встроенный эмулятор с 6 авто.',
    ),
  ];

  Future<void> _close({bool openPicker = false}) async {
    await OnboardingGuideDialog.markSeen();
    if (!mounted) return;
    Navigator.of(context).pop();
    if (openPicker) widget.onOpenAdapterPicker();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final current = _steps[_step];
    final isLast = _step == _steps.length - 1;

    return AlertDialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  'assets/images/app_icon.png',
                  width: 58,
                  height: 58,
                  errorBuilder: (_, _, _) => Icon(Icons.radar, size: 46, color: p.accent),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Подключение адаптера',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_steps.length, (i) {
                  final active = i == _step;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: active ? p.accent : p.cardBorder,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Icon(current.icon, size: 28, color: p.accent),
                    const SizedBox(height: 8),
                    Text(
                      current.title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      current.body,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _close(),
          child: const Text('Закрыть'),
        ),
        if (!isLast)
          FilledButton(
            onPressed: () => setState(() => _step++),
            child: const Text('Далее'),
          )
        else
          FilledButton(
            onPressed: () => _close(openPicker: true),
            child: const Text('Выбрать адаптер'),
          ),
      ],
    );
  }
}
