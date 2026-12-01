import 'package:flutter/material.dart';

import 'package:endurain/core/services/mobile_backup_service.dart';

/// Карточка зашифрованного бэкапа локальных данных на сервере.
class MobileBackupCard extends StatefulWidget {
  const MobileBackupCard({super.key});

  @override
  State<MobileBackupCard> createState() => _MobileBackupCardState();
}

class _MobileBackupCardState extends State<MobileBackupCard> {
  final _passphraseController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _passphraseController.dispose();
    super.dispose();
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red : Colors.green,
    ));
  }

  Future<void> _run(Future<void> Function() action) async {
    final passphrase = _passphraseController.text.trim();
    if (passphrase.length < 6) {
      _snack('Пароль бэкапа — минимум 6 символов', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack('Ошибка: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Резервная копия', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'Настройки, список датчиков и API-ключ шифруются на устройстве '
              'и хранятся на сервере. Пароль серверу не известен — сохраните его.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passphraseController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Пароль бэкапа',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() => MobileBackupService.instance
                            .upload(_passphraseController.text.trim())),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Сохранить'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final restored = await MobileBackupService.instance
                                  .downloadAndRestore(
                                      _passphraseController.text.trim());
                              _snack(restored
                                  ? 'Данные восстановлены'
                                  : 'На сервере нет бэкапа');
                            }),
                    icon: const Icon(Icons.restore_outlined),
                    label: const Text('Восстановить'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
