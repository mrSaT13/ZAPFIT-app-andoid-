import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:endurain/core/di/service_locator.dart';
import 'package:endurain/core/services/api_client.dart';
import 'package:endurain/core/services/app_settings_controller.dart';
import 'package:endurain/core/services/secure_storage_service.dart';

/// Зашифрованный бэкап локального состояния пользователя.
///
/// Сервер хранит только непрозрачный шифртекст: пароль и ключ шифрования
/// никогда его не покидают. Используется при смене package-имени приложения.
class MobileBackupService {
  MobileBackupService._();

  static final MobileBackupService instance = MobileBackupService._();

  static const String _endpoint = '/api/v1/profile/mobile-backup';
  static const int _schemaVersion = 1;
  static const int _saltLength = 16;
  static const int _ivLength = 12;

  ApiClient get _apiClient => serviceLocator<ApiClient>();
  final SecureStorageService _storage = SecureStorageService();

  Future<String> createCiphertext(String passphrase) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = <String, dynamic>{
      'schema': _schemaVersion,
      'createdAt': DateTime.now().toIso8601String(),
      'prefs': await _exportPrefs(prefs),
      'secure': await _storage.exportForBackup(),
    };

    final salt = enc.SecureRandom(_saltLength).bytes;
    final key = enc.Key(Uint8List.fromList(_pbkdf2(passphrase, salt)));
    final iv = enc.IV.fromSecureRandom(_ivLength);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));
    final encrypted = encrypter.encrypt(jsonEncode(payload), iv: iv);

    final blob = <int>[
      ...salt,
      ...iv.bytes,
      ...encrypted.bytes,
    ];
    return base64Encode(blob);
  }

  Future<void> upload(String passphrase) async {
    final ciphertext = await createCiphertext(passphrase);
    final response = await _apiClient.put(
      _endpoint,
      body: <String, dynamic>{
        'ciphertext': ciphertext,
        'schema_version': _schemaVersion,
      },
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Не удалось сохранить бэкап: ${response.statusCode}');
    }
  }

  /// Скачивает бэкап и возвращает true, если он был применён.
  Future<bool> downloadAndRestore(String passphrase) async {
    final response = await _apiClient.get(_endpoint);
    if (response.statusCode == 404) return false;
    if (response.statusCode != 200) {
      throw Exception('Не удалось получить бэкап: ${response.statusCode}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final ciphertext = body['ciphertext'] as String?;
    if (ciphertext == null || ciphertext.isEmpty) return false;

    final raw = base64Decode(ciphertext);
    if (raw.length <= _saltLength + _ivLength) {
      throw Exception('Повреждённый бэкап');
    }

    final salt = Uint8List.sublistView(raw, 0, _saltLength);
    final iv = enc.IV(Uint8List.sublistView(raw, _saltLength, _saltLength + _ivLength));
    final encryptedBytes = Uint8List.sublistView(raw, _saltLength + _ivLength);
    final key = enc.Key(Uint8List.fromList(_pbkdf2(passphrase, salt)));
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.gcm));

    String plaintext;
    try {
      plaintext = encrypter.decrypt(enc.Encrypted(encryptedBytes), iv: iv);
    } catch (_) {
      throw Exception('Неверный пароль или повреждённый бэкап');
    }

    final payload = jsonDecode(plaintext) as Map<String, dynamic>;
    final prefsMap = payload['prefs'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final prefs = await SharedPreferences.getInstance();
    for (final entry in prefsMap.entries) {
      final keyName = entry.key;
      final value = entry.value;
      if (value is bool) {
        await prefs.setBool(keyName, value);
      } else if (value is int) {
        await prefs.setInt(keyName, value);
      } else if (value is double) {
        await prefs.setDouble(keyName, value);
      } else if (value is List) {
        await prefs.setStringList(
          keyName,
          value.map((e) => e.toString()).toList(),
        );
      } else if (value is String) {
        await prefs.setString(keyName, value);
      }
    }

    final secureMap = payload['secure'] as Map<String, dynamic>? ?? <String, dynamic>{};
    await _storage.importFromBackup(secureMap);
    await AppSettingsController.instance.load();

    debugPrint('MobileBackup: restored ${prefsMap.length} preferences');
    return true;
  }

  static Future<Map<String, dynamic>> _exportPrefs(
    SharedPreferences prefs,
  ) async {
    final result = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      final value = prefs.get(key);
      if (value != null) result[key] = value;
    }
    return result;
  }

  /// PBKDF2-HMAC-SHA256, 100 000 итераций, 32-байтовый ключ.
  static List<int> _pbkdf2(String password, List<int> salt) {
    const iterations = 100000;
    const dkLength = 32;
    final hmac = Hmac(sha256, utf8.encode(password));
    final blocks = (dkLength / 32).ceil();
    final output = <int>[];

    for (var block = 1; block <= blocks; block++) {
      final counter = <int>[
        (block >> 24) & 0xFF,
        (block >> 16) & 0xFF,
        (block >> 8) & 0xFF,
        block & 0xFF,
      ];
      var u = hmac.convert(<int>[...salt, ...counter]).bytes;
      var t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      output.addAll(t);
    }
    return output.sublist(0, dkLength);
  }
}
