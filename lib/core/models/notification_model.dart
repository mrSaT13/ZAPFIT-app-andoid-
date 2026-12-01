class NotificationRecord {
  final int id;
  final int userId;
  final int? type;
  final Map<String, dynamic>? options;
  final bool read;
  final DateTime? createdAt;

  NotificationRecord({
    required this.id,
    required this.userId,
    this.type,
    this.options,
    required this.read,
    this.createdAt,
  });

  factory NotificationRecord.fromJson(Map<String, dynamic> json) {
    return NotificationRecord(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num).toInt(),
      type: (json['type'] as num?)?.toInt(),
      options: json['options'] != null ? Map<String, dynamic>.from(json['options'] as Map) : null,
      read: (json['read'] as bool?) ?? false,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'] as String) : null,
    );
  }

  /// Notification type labels matching server constants.
  String get title {
    switch (type) {
      case 1: return 'Новая активность';
      case 2: return 'Дубликат активности';
      case 3: return 'Новый комментарий';
      case 4: return 'Упоминание в комментарии';
      case 11: return 'Запрос на подписку';
      case 12: return 'Подписка принята';
      case 13: return 'Активность подписок';
      case 21: return 'Токен Garmin истёк';
      case 31: return 'Личный рекорд';
      case 32: return 'Цель достигнута';
      case 41: return 'Напоминание о тренировке';
      case 42: return 'Пропущенная тренировка';
      case 43: return 'Подготовка к соревнованию';
      case 51: return 'Обслуживание снаряжения';
      case 52: return 'Деталь изношена';
      case 61: return 'Резервная копия';
      case 71: return 'Новый вход в аккаунт';
      case 72: return 'Безопасность аккаунта';
      case 101: return 'Заявка на регистрацию';
      default: return 'Уведомление';
    }
  }

  String get message {
    final userName = options?['user_name'] as String?;
    final userUsername = options?['user_username'] as String?;
    final suffix = userUsername != null ? ' (@$userUsername)' : '';
    final who = userName != null ? '$userName$suffix' : 'Пользователь';
    switch (type) {
      case 1:
        return 'Новая тренировка добавлена в ленту';
      case 2:
        return 'Обнаружен дубликат тренировки по времени начала';
      case 3:
        return 'К вашей активности оставили комментарий';
      case 4:
        return '$who упомянул(а) вас в комментарии';
      case 11:
        return '$who хочет подписаться на вас';
      case 12:
        return '$who принял вашу подписку';
      case 13:
        final count = options?['count'];
        return count is int && count > 0
            ? '$count новых завершённых тренировок у подписок'
            : 'Есть новые завершённые тренировки у подписок';
      case 21:
        return 'Токен Garmin Connect истёк. Переподключите интеграцию в настройках.';
      case 31:
        return (options?['message'] as String?) ?? 'Вы установили новый личный рекорд';
      case 32:
        return (options?['message'] as String?) ?? 'Вы достигли цели';
      case 41:
        return (options?['message'] as String?) ?? 'Скоро запланированная тренировка';
      case 42:
        return (options?['message'] as String?) ?? 'Запланированная тренировка не выполнена';
      case 43:
        return (options?['message'] as String?) ?? 'Напоминание о подготовке к соревнованию';
      case 51: {
        final gear = options?['gear_name'] as String? ?? 'Снаряжение';
        return '$gear: требуется обслуживание';
      }
      case 52: {
        final comp = options?['component_name'] as String? ?? options?['component_type'] as String? ?? 'Деталь';
        final gear = options?['gear_name'] as String? ?? 'снаряжение';
        return '$comp ($gear) — пора заменить';
      }
      case 61:
        return (options?['message'] as String?) ?? 'Давно не создавалась резервная копия данных';
      case 71: {
        final parts = [options?['device_type'], options?['operating_system'], options?['browser']]
            .whereType<String>()
            .where((e) => e.isNotEmpty)
            .join(' ');
        return parts.isNotEmpty ? 'Вход: $parts' : 'Выполнен вход с нового устройства';
      }
      case 72: {
        const changes = {
          'password_changed': 'Пароль аккаунта был изменён',
          'mfa_enabled': 'MFA включена',
          'mfa_disabled': 'MFA отключена',
          'api_key_created': 'Создан новый API-ключ',
          'api_key_revoked': 'API-ключ отозван',
          'api_key_deleted': 'API-ключ удалён',
        };
        final ct = options?['change_type'] as String?;
        return changes[ct] ?? 'Важное изменение безопасности аккаунта';
      }
      case 101:
        return '$who запросил регистрацию';
      default:
        return 'У вас новое уведомление';
    }
  }

  /// Navigation route info for tapping a notification.
  Map<String, dynamic>? get navigationTarget {
    switch (type) {
      case 1:
      case 2:
      case 3:
      case 4:
      case 31:
        final activityId = options?['activity_id'];
        if (activityId != null) {
          return {'route': 'activity', 'params': {'id': activityId}};
        }
        return null;
      case 11:
        return {'route': 'notifications'};
      case 12:
        final userId = options?['user_id'];
        if (userId != null) {
          return {'route': 'user', 'params': {'id': userId}};
        }
        return null;
      case 13:
        return {'route': 'feed'};
      case 21:
        return {'route': 'settings', 'queryParams': {'tab': 'integrations'}};
      case 32:
        return {'route': 'settings', 'queryParams': {'tab': 'goals'}};
      case 41:
      case 42:
        return {'route': 'workouts'};
      case 43:
        return {'route': 'competitions'};
      case 51:
      case 52:
        final gearId = options?['gear_id'];
        if (gearId != null) {
          return {'route': 'gear', 'params': {'id': gearId}};
        }
        return {'route': 'gear'};
      case 61:
        return {'route': 'settings', 'queryParams': {'tab': 'system'}};
      case 71:
      case 72:
        return {'route': 'settings', 'queryParams': {'tab': 'security'}};
      case 101:
        final userUsername = options?['user_username'];
        return {
          'route': 'settings',
          'queryParams': {'tab': 'users', if (userUsername != null) 'username': userUsername},
        };
      default:
        return null;
    }
  }
}
