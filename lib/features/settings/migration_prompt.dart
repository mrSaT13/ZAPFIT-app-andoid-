import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:endurain/core/services/mobile_backup_service.dart';

/// Однократный диалог после установки приложения с новым package name.
class MigrationPrompt {
  static const String _flagKey = 'zapfit_migration_prompt_done';

  static Future<void> maybeShow(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_flagKey) ?? false) return;

    final passphraseController = TextEditingController();
    var restored = false;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Перенести данные?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Если вы пользовались предыдущей версией ZAPFIT, введите пароль '
              'резервной копии, чтобы восстановить настройки, датчики и API-ключ. '
              'Основные данные подтянутся с сервера после входа.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passphraseController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Пароль бэкапа',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Пропустить'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Восстановить'),
          ),
        ],
      ),
    );

    if (result == true && passphraseController.text.trim().isNotEmpty) {
      try {
        restored = await MobileBackupService.instance
            .downloadAndRestore(passphraseController.text.trim());
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Не удалось восстановить: $e'),
            backgroundColor: Colors.red,
          ));
        }
      }
    }

    await prefs.setBool(_flagKey, true);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(restored ? 'Данные восстановлены' : 'Пропущено'),
      ));
    }
  }
}
