import 'dart:convert';
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:endurain/core/services/app_settings_controller.dart';

/// Сбор сырых пакетов BLE-датчиков для диагностики.
///
/// Работает только когда включён тумблер «Помочь разработчику»
/// в настройках. При выключенном тумблере сервис не буферизует
/// ничего, не создаёт файлы и не показывает кнопки в UI.
class DevCaptureService {
  DevCaptureService._();

  static final DevCaptureService instance = DevCaptureService._();

  /// Защита от бесконечного роста буфера во время длинной тренировки.
  static const int maxEntries = 10000;

  String? _sessionId;
  final List<Map<String, dynamic>> _entries = [];

  bool get isEnabled => AppSettingsController.instance.devCaptureEnabled;
  bool get isCapturing => _sessionId != null;
  int get capturedCount => _entries.length;

  void startSession(String sessionId) {
    if (!isEnabled) {
      _sessionId = null;
      _entries.clear();
      return;
    }
    _sessionId = sessionId;
    _entries.clear();
  }

  void stopSession() {
    _sessionId = null;
    _entries.clear();
  }

  void record({
    required String deviceId,
    required String serviceUuid,
    required String characteristicUuid,
    required List<int> raw,
    required Map<String, dynamic> parsed,
  }) {
    final sessionId = _sessionId;
    if (sessionId == null || !isEnabled) return;
    if (_entries.length >= maxEntries) return;

    _entries.add(<String, dynamic>{
      't': DateTime.now().toIso8601String(),
      'deviceId': deviceId,
      'service': serviceUuid,
      'characteristic': characteristicUuid,
      'rawHex': raw.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      'parsed': parsed,
    });
  }

  /// Завершает сессию и записывает JSON в локальное хранилище приложения.
  /// Возвращает путь к файлу или null, если сбор был выключен.
  Future<String?> finishSession(String sessionId) async {
    if (_sessionId != sessionId || !isEnabled) {
      stopSession();
      return null;
    }

    final entries = List<Map<String, dynamic>>.from(_entries);
    stopSession();

    try {
      final info = await PackageInfo.fromPlatform();
      final payload = <String, dynamic>{
        'schema': 1,
        'sessionId': sessionId,
        'appVersion': '${info.version}+${info.buildNumber}',
        'finishedAt': DateTime.now().toIso8601String(),
        'entryCount': entries.length,
        'entries': entries,
      };

      final documents = await getApplicationDocumentsDirectory();
      final dir = Directory('${documents.path}${Platform.pathSeparator}dev');
      await dir.create(recursive: true);
      final file = File(
        '${dir.path}${Platform.pathSeparator}dev_session_${_safeName(sessionId)}.json',
      );
      await file.writeAsString(jsonEncode(payload));
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Есть ли сохранённый JSON для этой записи.
  Future<bool> hasSession(String sessionId) async {
    if (!isEnabled) return false;
    final path = await sessionPath(sessionId);
    return path != null;
  }

  Future<String?> sessionPath(String sessionId) async {
    try {
      final documents = await getApplicationDocumentsDirectory();
      final path =
          '${documents.path}${Platform.pathSeparator}dev${Platform.pathSeparator}dev_session_${_safeName(sessionId)}.json';
      final file = File(path);
      return await file.exists() ? path : null;
    } catch (_) {
      return null;
    }
  }

  /// Открыть системный диалог «Поделиться/Сохранить» с JSON.
  Future<void> shareSession(String sessionId) async {
    final path = await sessionPath(sessionId);
    if (path == null) return;
    try {
      final content = await File(path).readAsString();
      await SharePlus.instance.share(
        ShareParams(
          text: content,
          subject: 'ZAPFIT dev session $sessionId',
        ),
      );
    } catch (_) {}
  }

  static String _safeName(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  }
}
