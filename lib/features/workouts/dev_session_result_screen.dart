import 'package:flutter/material.dart';

import 'package:endurain/shared/widgets/dev_session_button.dart';

/// Экран итогов живой тренировки в диагностическом режиме.
/// Показывается только когда включён тумблер «Помочь разработчику».
class DevSessionResultScreen extends StatelessWidget {
  const DevSessionResultScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Итоги тренировки'),
        actions: [DevSessionButton(sessionId: sessionId)],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_outline, size: 56, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'Тренировка сохранена',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Данные датчиков записаны в JSON. Нажмите кнопку DEV '
                'в верхнем углу, чтобы сохранить или отправить файл.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
