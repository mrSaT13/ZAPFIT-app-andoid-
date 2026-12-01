import 'package:flutter/material.dart';

import 'package:endurain/core/services/dev_capture_service.dart';

/// Кнопка «DEV» в верхнем углу экрана итогов/деталей.
///
/// Показывается только когда включён режим «Помочь разработчику»
/// и для этой сессии действительно сохранён JSON с данными датчиков.
class DevSessionButton extends StatefulWidget {
  const DevSessionButton({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<DevSessionButton> createState() => _DevSessionButtonState();
}

class _DevSessionButtonState extends State<DevSessionButton> {
  bool _available = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void didUpdateWidget(covariant DevSessionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) _check();
  }

  Future<void> _check() async {
    final available = await DevCaptureService.instance.hasSession(widget.sessionId);
    if (!mounted) return;
    setState(() => _available = available);
  }

  Future<void> _share() async {
    await DevCaptureService.instance.shareSession(widget.sessionId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('JSON с данными датчиков подготовлен')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Сохранить данные датчиков (DEV)',
      icon: const Icon(Icons.bug_report_outlined),
      onPressed: _share,
    );
  }
}
