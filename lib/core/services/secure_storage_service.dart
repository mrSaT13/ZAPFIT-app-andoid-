import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:endurain/core/utils/url_utils.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  // Legacy key kept for migration/compat; primary mirror.
  static const _serverUrlKey = 'server_url';
  static const _serverUrlPrimaryKey = 'server_url_primary';
  static const _serverBackupUrlsKey = 'server_backup_urls';
  static const _serverActiveUrlKey = 'server_active_url';

  static const _usernameKey = 'username';
  static const _passwordKey = 'password';
  // [comment removed - encoding corrupted]
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _sessionIdKey = 'session_id';
  static const _csrfTokenKey = 'csrf_token';
  static const _pkceVerifierKey = 'pkce_verifier';
  static const _tileServerUrlKey = 'tile_server_url';
  static const _tileServerAttributionKey = 'tile_server_attribution';
  static const _mapBackgroundColorKey = 'map_background_color';
  static const _mfaSecretKey = 'mfa_secret';
  static const _ollamaApiKey = 'ollama_api_key';

  Future<String?> read({required String key}) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      return null;
    }
  }

  Future<void> write({required String key, required String value}) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> delete({required String key}) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      rethrow;
    }
  }

  /// Ключи, которые разрешено переносить в зашифрованном бэкапе.
  /// Пароль и токены намеренно исключены — после переезда пользователь
  /// всё равно логинится заново.
  static const List<String> backupKeys = <String>[
    _serverUrlKey,
    _serverUrlPrimaryKey,
    _serverBackupUrlsKey,
    _serverActiveUrlKey,
    _usernameKey,
    _tileServerUrlKey,
    _tileServerAttributionKey,
    _mapBackgroundColorKey,
    _mfaSecretKey,
    _ollamaApiKey,
  ];

  Future<Map<String, String>> exportForBackup() async {
    final result = <String, String>{};
    for (final key in backupKeys) {
      final value = await read(key: key);
      if (value != null && value.isNotEmpty) result[key] = value;
    }
    return result;
  }

  Future<void> importFromBackup(Map<String, dynamic> values) async {
    for (final key in backupKeys) {
      final value = values[key];
      if (value is String && value.isNotEmpty) {
        await write(key: key, value: value);
      }
    }
  }

  Future<void> saveAuthTokens({
    String? accessToken,
    String? refreshToken,
    String? sessionId,
    String? csrfToken,
  }) async {
    if (accessToken != null) await setAccessToken(accessToken);
    if (refreshToken != null) await setRefreshToken(refreshToken);
    if (sessionId != null) await setSessionId(sessionId);
    if (csrfToken != null) await setCsrfToken(csrfToken);
  }

  Future<void> clearAuthTokens() async {
    await deleteAccessToken();
    await deleteRefreshToken();
    await deleteSessionId();
    await deleteCsrfToken();
    await deletePkceVerifier();
  }

  Future<String?> getPkceVerifier() => read(key: _pkceVerifierKey);
  Future<void> setPkceVerifier(String v) =>
      write(key: _pkceVerifierKey, value: v);
  Future<void> deletePkceVerifier() => delete(key: _pkceVerifierKey);

  String _normalizeUrl(String url) {
    var v = url.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) {
      v = 'https://$v';
    }
    return UrlUtils.normalizeBaseUrl(v);
  }

  /// Эффективный (активный) URL сервера — используется для всех запросов.
  /// При отсутствии новой схемы прозрачно использует legacy `server_url`.
  Future<String?> getServerUrl() async {
    return getEffectiveServerUrl();
  }

  Future<String?> getEffectiveServerUrl() async {
    final active = await getActiveServerUrl();
    if (active != null && active.isNotEmpty) return active;
    final primary = await getPrimaryServerUrl();
    if (primary != null && primary.isNotEmpty) return primary;
    final legacy = await read(key: _serverUrlKey);
    return legacy != null && legacy.isNotEmpty ? _normalizeUrl(legacy) : null;
  }

  /// Основной (исходный) адрес, заданный при настройке/логине.
  Future<String?> getPrimaryServerUrl() async {
    final primary = await read(key: _serverUrlPrimaryKey);
    if (primary != null && primary.isNotEmpty) return _normalizeUrl(primary);
    final legacy = await read(key: _serverUrlKey);
    if (legacy != null && legacy.isNotEmpty) return _normalizeUrl(legacy);
    return null;
  }

  /// Устанавливает основной адрес сервера (при логине/настройке).
  /// Сбрасывает запасные адреса и активный выбор.
  Future<void> setServerUrl(String url) async {
    final normalized = _normalizeUrl(url);
    if (normalized.isEmpty) return;
    await write(key: _serverUrlPrimaryKey, value: normalized);
    await write(key: _serverUrlKey, value: normalized);
    await delete(key: _serverActiveUrlKey);
    await write(key: _serverBackupUrlsKey, value: jsonEncode(<String>[]));
  }

  Future<List<String>> getBackupServerUrls() async {
    final raw = await read(key: _serverBackupUrlsKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final result = <String>[];
        final primary = await getPrimaryServerUrl();
        for (final e in decoded) {
          final v = _normalizeUrl(e.toString());
          if (v.isEmpty) continue;
          if (primary != null && v == primary) continue;
          if (!result.contains(v)) result.add(v);
        }
        return result;
      }
    } catch (_) {}
    return <String>[];
  }

  Future<String?> getActiveServerUrl() async {
    final active = await read(key: _serverActiveUrlKey);
    if (active == null || active.trim().isEmpty) return null;
    final v = _normalizeUrl(active);
    return v.isEmpty ? null : v;
  }

  /// Все известные адреса: основной + запасные (без дублей).
  Future<List<String>> getAllServerUrls() async {
    final primary = await getPrimaryServerUrl();
    final backups = await getBackupServerUrls();
    final result = <String>[];
    void add(String? u) {
      if (u == null) return;
      final v = _normalizeUrl(u);
      if (v.isEmpty) return;
      if (!result.contains(v)) result.add(v);
    }

    add(primary);
    for (final b in backups) {
      add(b);
    }
    return result;
  }

  Future<void> _saveBackups(List<String> backups) async {
    final primary = await getPrimaryServerUrl();
    final cleaned = <String>[];
    for (final b in backups) {
      final v = _normalizeUrl(b);
      if (v.isEmpty) continue;
      if (primary != null && v == primary) continue;
      if (!cleaned.contains(v)) cleaned.add(v);
    }
    await write(key: _serverBackupUrlsKey, value: jsonEncode(cleaned));
  }

  /// Установить активный адрес (null/пусто или равный основному = основной).
  Future<void> setActiveServerUrl(String? url) async {
    final primary = await getPrimaryServerUrl();
    final v = (url ?? '').trim();
    if (v.isEmpty || (primary != null && _normalizeUrl(v) == primary)) {
      await delete(key: _serverActiveUrlKey);
      return;
    }
    await write(key: _serverActiveUrlKey, value: _normalizeUrl(v));
  }

  Future<bool> addBackupServerUrl(String url) async {
    final primary = await getPrimaryServerUrl();
    final v = _normalizeUrl(url);
    if (v.isEmpty) return false;
    if (primary != null && v == primary) return false;
    final backups = await getBackupServerUrls();
    if (backups.contains(v)) return false;
    backups.add(v);
    await _saveBackups(backups);
    return true;
  }

  Future<bool> updateBackupServerUrl(String oldUrl, String newUrl) async {
    final oldV = _normalizeUrl(oldUrl);
    final newV = _normalizeUrl(newUrl);
    if (oldV.isEmpty || newV.isEmpty) return false;
    final primary = await getPrimaryServerUrl();
    final backups = await getBackupServerUrls();
    final idx = backups.indexOf(oldV);
    if (idx == -1) return false;

    if (primary != null && newV == primary) {
      backups.removeAt(idx);
    } else if (backups.contains(newV) && newV != oldV) {
      backups.removeAt(idx);
    } else {
      backups[idx] = newV;
    }
    await _saveBackups(backups);

    final active = await getActiveServerUrl();
    if (active == oldV) {
      if (primary != null && newV == primary) {
        await setActiveServerUrl(null);
      } else if (backups.contains(newV)) {
        await setActiveServerUrl(newV);
      } else {
        await setActiveServerUrl(null);
      }
    }
    return true;
  }

  Future<bool> removeBackupServerUrl(String url) async {
    final v = _normalizeUrl(url);
    if (v.isEmpty) return false;
    final backups = await getBackupServerUrls();
    final existed = backups.remove(v);
    if (!existed) return false;
    await _saveBackups(backups);
    final active = await getActiveServerUrl();
    if (active == v) {
      await setActiveServerUrl(null);
    }
    return true;
  }

  Future<String?> getUsername() => read(key: _usernameKey);
  Future<void> setUsername(String u) => write(key: _usernameKey, value: u);

  Future<String?> getPassword() => read(key: _passwordKey);
  Future<void> setPassword(String p) => write(key: _passwordKey, value: p);

  // [comment removed - encoding corrupted]
  // [comment removed - encoding corrupted]

  Future<String?> getAccessToken() => read(key: _accessTokenKey);
  Future<void> setAccessToken(String t) =>
      write(key: _accessTokenKey, value: t);
  Future<void> deleteAccessToken() => delete(key: _accessTokenKey);

  Future<String?> getRefreshToken() => read(key: _refreshTokenKey);
  Future<void> setRefreshToken(String t) =>
      write(key: _refreshTokenKey, value: t);
  Future<void> deleteRefreshToken() => delete(key: _refreshTokenKey);

  Future<String?> getSessionId() => read(key: _sessionIdKey);
  Future<void> setSessionId(String s) => write(key: _sessionIdKey, value: s);
  Future<void> deleteSessionId() => delete(key: _sessionIdKey);

  Future<String?> getCsrfToken() => read(key: _csrfTokenKey);
  Future<void> setCsrfToken(String t) => write(key: _csrfTokenKey, value: t);
  Future<void> deleteCsrfToken() => delete(key: _csrfTokenKey);

  Future<String?> getTileServerUrl() => read(key: _tileServerUrlKey);
  Future<void> setTileServerUrl(String url) =>
      write(key: _tileServerUrlKey, value: url);

  Future<String?> getTileServerAttribution() =>
      read(key: _tileServerAttributionKey);
  Future<void> setTileServerAttribution(String attr) =>
      write(key: _tileServerAttributionKey, value: attr);

  Future<String?> getMapBackgroundColor() => read(key: _mapBackgroundColorKey);
  Future<void> setMapBackgroundColor(String color) =>
      write(key: _mapBackgroundColorKey, value: color);

  Future<bool> isAuthenticated() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  Future<String?> getMfaSecret() => read(key: _mfaSecretKey);
  Future<void> setMfaSecret(String v) => write(key: _mfaSecretKey, value: v);
  Future<void> deleteMfaSecret() => delete(key: _mfaSecretKey);

  Future<String?> getOllamaApiKey() => read(key: _ollamaApiKey);
  Future<void> setOllamaApiKey(String v) =>
      write(key: _ollamaApiKey, value: v);
  Future<void> deleteOllamaApiKey() => delete(key: _ollamaApiKey);
}
