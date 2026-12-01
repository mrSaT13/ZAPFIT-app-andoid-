import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/core/services/secure_storage_service.dart';
import 'package:endurain/core/services/auth_service.dart';
import 'package:endurain/core/services/api_client.dart';
import 'package:endurain/core/di/service_locator.dart';
import 'package:endurain/core/utils/platform_utils.dart';
import 'package:endurain/core/utils/validators.dart';
import 'package:endurain/core/utils/dialog_utils.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/utils/url_utils.dart';
import 'package:endurain/core/utils/trusted_http_client.dart';

class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key, this.onLogout});

  final VoidCallback? onLogout;

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tileServerUrlController = TextEditingController();
  final _storage = SecureStorageService();
  final _authService = AuthService();
  bool _isLoading = true;
  String _serverUrl = '';
  List<String> _backupUrls = const [];
  String? _activeUrl;
  String _username = '';
  bool _notifSocial = true;
  bool _notifTraining = true;
  bool _notifGear = true;
  bool _notifService = true;
  bool _notifSecurity = true;
  bool _notifLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _tileServerUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final l10n = AppLocalizations.of(context)!;
    final serverUrl = await _storage.getServerUrl();
    final backupUrls = await _storage.getBackupServerUrls();
    final activeUrl = await _storage.getActiveServerUrl();
    final username = await _storage.getUsername();
    final tileServerUrl = await _storage.getTileServerUrl();

    if (mounted) {
      setState(() {
        _serverUrl = serverUrl ?? l10n.notConfigured;
        _backupUrls = backupUrls;
        _activeUrl = activeUrl;
        _username = username ?? l10n.notLoggedIn;
        _tileServerUrlController.text =
            tileServerUrl ?? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
        _isLoading = false;
      });
    }
    await _loadNotificationSettings();
  }

  Future<void> _loadNotificationSettings() async {
    try {
      final api = serviceLocator<ApiClient>();
      final resp = await api.get('/api/v1/profile/notification-settings');
      if (resp.statusCode == 200 && mounted) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        setState(() {
          _notifSocial = data['social_enabled'] as bool? ?? true;
          _notifTraining = data['training_enabled'] as bool? ?? true;
          _notifGear = data['gear_enabled'] as bool? ?? true;
          _notifService = data['service_enabled'] as bool? ?? true;
          _notifSecurity = data['security_enabled'] as bool? ?? true;
          _notifLoading = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _notifLoading = false);
  }

  Future<void> _saveNotificationSettings() async {
    try {
      final api = serviceLocator<ApiClient>();
      await api.put('/api/v1/profile/notification-settings', body: {
        'social_enabled': _notifSocial,
        'training_enabled': _notifTraining,
        'gear_enabled': _notifGear,
        'service_enabled': _notifService,
        'security_enabled': _notifSecurity,
      });
    } catch (_) {}
  }

  Widget _buildNotificationSettingsSection({required bool cupertino}) {
    final tiles = <Widget>[
      _notifSwitch(
        cupertino: cupertino,
        title: 'Социальные',
        subtitle: 'Комментарии, упоминания, подписки, дайджест активностей',
        value: _notifSocial,
        onChanged: (v) => setState(() { _notifSocial = v; _saveNotificationSettings(); }),
      ),
      _notifSwitch(
        cupertino: cupertino,
        title: 'Тренировки и прогресс',
        subtitle: 'Рекорды, цели, напоминания о тренировках и соревнованиях',
        value: _notifTraining,
        onChanged: (v) => setState(() { _notifTraining = v; _saveNotificationSettings(); }),
      ),
      _notifSwitch(
        cupertino: cupertino,
        title: 'Снаряжение',
        subtitle: 'Обслуживание и износ деталей',
        value: _notifGear,
        onChanged: (v) => setState(() { _notifGear = v; _saveNotificationSettings(); }),
      ),
      _notifSwitch(
        cupertino: cupertino,
        title: 'Сервисные',
        subtitle: 'Бэкап, дубликаты, Garmin, системные уведомления',
        value: _notifService,
        onChanged: (v) => setState(() { _notifService = v; _saveNotificationSettings(); }),
      ),
      _notifSwitch(
        cupertino: cupertino,
        title: 'Безопасность',
        subtitle: 'Новые входы, пароль, MFA, API-ключи',
        value: _notifSecurity,
        onChanged: (v) => setState(() { _notifSecurity = v; _saveNotificationSettings(); }),
      ),
    ];

    if (cupertino) {
      return CupertinoListSection.insetGrouped(
        header: const Text('Уведомления'),
        children: _notifLoading
            ? [const CupertinoListTile(title: Text('Загрузка...'))]
            : tiles,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Уведомления', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Выберите категории push-уведомлений', style: TextStyle(fontSize: 12, color: Colors.grey)),
            if (_notifLoading)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
            else
              ...tiles,
          ],
        ),
      ),
    );
  }

  Widget _notifSwitch({
    required bool cupertino,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    if (cupertino) {
      return CupertinoListTile(
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: CupertinoSwitch(value: value, onChanged: onChanged),
      );
    }
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;

    try {
      await _storage.setTileServerUrl(_tileServerUrlController.text.trim());

      if (mounted) {
        await DialogUtils.showSuccessDialog(
          context,
          l10n.savedSuccessfully,
          onDismiss: () => Navigator.pop(context),
        );
      }
    } catch (e) {
      if (mounted) {
        await DialogUtils.showErrorDialog(context, e.toString());
      }
    }
  }

  Future<void> _handleLogout() async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await DialogUtils.showConfirmDialog(
      context,
      title: l10n.logoutConfirmTitle,
      message: l10n.logoutConfirmMessage,
      confirmText: l10n.logout,
      isDestructive: true,
    );

    if (confirmed && mounted) {
      await _authService.logout();
      if (mounted) {
        Navigator.pop(context);
        widget.onLogout?.call();
      }
    }
  }

  String _serverUrlsSubtitle() {
    final active = (_activeUrl ?? '').trim();
    if (_backupUrls.isEmpty) {
      return _serverUrl.isEmpty ? '' : _serverUrl;
    }
    final who = active.isNotEmpty ? 'Активен запасной' : 'Активен основной';
    return '$who · ${_serverUrl}\nЗапасных: ${_backupUrls.length}';
  }

  Future<void> _openServerUrlsManager() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ServerUrlsDialog(
        storage: _storage,
      ),
    );
    if (mounted) {
      await _loadSettings();
    }
  }

  Widget _buildServerUrlTile({required bool cupertino}) {
    final l10n = AppLocalizations.of(context)!;
    final subtitle = _serverUrlsSubtitle();
    if (cupertino) {
      return CupertinoListTile(
        title: Text(l10n.serverUrl),
        subtitle: Text(subtitle.isEmpty ? _serverUrl : subtitle),
        trailing: const CupertinoListTileChevron(),
        onTap: _openServerUrlsManager,
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        l10n.serverUrl,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(subtitle.isEmpty ? _serverUrl : subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: _openServerUrlsManager,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Cupertino style for iOS/macOS
    if (PlatformUtils.isApplePlatform) {
      if (_isLoading) {
        return const CupertinoPageScaffold(
          navigationBar: CupertinoNavigationBar(),
          child: Center(child: CupertinoActivityIndicator()),
        );
      }

      return CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: Text(l10n.serverSettingsTitle),
        ),
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(UIConstants.paddingStandard),
              children: [
                CupertinoListSection.insetGrouped(
                  header: Text(l10n.loggedIn),
                  children: [
                    _buildServerUrlTile(cupertino: true),
                    CupertinoListTile(
                      title: Text(l10n.username),
                      subtitle: Text(_username),
                    ),
                    CupertinoListTile(
                      leading: const Icon(
                        CupertinoIcons.square_arrow_right,
                        color: CupertinoColors.systemRed,
                      ),
                      title: Text(
                        l10n.logout,
                        style: const TextStyle(
                          color: CupertinoColors.systemRed,
                        ),
                      ),
                      onTap: _handleLogout,
                    ),
                  ],
                ),
                CupertinoListSection.insetGrouped(
                  header: Text(l10n.tileServerUrl),
                  children: [
                    CupertinoTextFormFieldRow(
                      controller: _tileServerUrlController,
                      placeholder: l10n.tileServerUrlHint,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      validator: (value) => Validators.validateUrl(value, l10n),
                      onFieldSubmitted: (_) => _saveSettings(),
                    ),
                  ],
                ),
                _buildNotificationSettingsSection(cupertino: true),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: UIConstants.paddingStandard,
                  ),
                  child: CupertinoButton.filled(
                    onPressed: _saveSettings,
                    child: Text(l10n.save),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Material style for Android
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.serverSettingsTitle)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.serverSettingsTitle)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(UIConstants.paddingStandard),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(UIConstants.paddingStandard),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.loggedIn,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildServerUrlTile(cupertino: false),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          l10n.username,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_username)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.logout, color: Colors.red),
                      title: Text(
                        l10n.logout,
                        style: const TextStyle(color: Colors.red),
                      ),
                      onTap: _handleLogout,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _tileServerUrlController,
              decoration: InputDecoration(
                labelText: l10n.tileServerUrl,
                hintText: l10n.tileServerUrlHint,
                border: const OutlineInputBorder(),
              ),
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              validator: (value) => Validators.validateUrl(value, l10n),
              onFieldSubmitted: (_) => _saveSettings(),
            ),
            const SizedBox(height: 16),
            _buildNotificationSettingsSection(cupertino: false),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saveSettings,
              child: Padding(
                padding: const EdgeInsets.all(UIConstants.paddingMedium),
                child: Text(l10n.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerUrlsDialog extends StatefulWidget {
  final SecureStorageService storage;
  const _ServerUrlsDialog({required this.storage});

  @override
  State<_ServerUrlsDialog> createState() => _ServerUrlsDialogState();
}

class _ServerUrlsDialogState extends State<_ServerUrlsDialog> {
  String _primary = '';
  List<String> _backups = const [];
  String? _active;
  Map<String, bool?> _status = {};
  bool _busy = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload({bool ping = true}) async {
    final primary = await widget.storage.getPrimaryServerUrl() ?? '';
    final backups = await widget.storage.getBackupServerUrls();
    final active = await widget.storage.getActiveServerUrl();
    if (!mounted) return;
    setState(() {
      _primary = primary;
      _backups = backups;
      _active = active;
      _loading = false;
    });
    if (ping) {
      await _pingAll();
    }
  }

  List<String> _urls() {
    final list = <String>[if (_primary.isNotEmpty) _primary, ..._backups];
    final seen = <String>{};
    return [
      for (final u in list)
        if (u.trim().isNotEmpty && seen.add(u.trim())) u.trim()
    ];
  }

  String _activeOrPrimary() {
    final a = (_active ?? '').trim();
    return a.isEmpty ? _primary : a;
  }

  Future<bool> _pingUrl(String url) async {
    try {
      final normalized = UrlUtils.normalizeBaseUrl(url);
      final uri = UrlUtils.buildUrl(
          normalized, ApiConstants.serverSettingsEndpoint);
      final resp = await trustedHttpClient.get(
        uri,
        headers: {ApiConstants.clientTypeHeader: ApiConstants.clientTypeValue},
      ).timeout(const Duration(seconds: 10));
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<void> _pingAll() async {
    final urls = _urls();
    if (!mounted) return;
    setState(() {
      _status = {for (final u in urls) u: null};
    });
    await Future.wait(urls.map((u) async {
      final ok = await _pingUrl(u);
      if (!mounted) return;
      setState(() => _status[u] = ok);
    }));
  }

  Future<void> _switchTo(String url) async {
    if (_busy) return;
    final target = url.trim();
    if (target.isEmpty) return;
    if (target == _activeOrPrimary()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Этот адрес уже активен')),
        );
      }
      return;
    }
    setState(() => _busy = true);
    try {
      final ok = await _pingUrl(target);
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Не удалось переключиться: сервер недоступен')),
        );
        return;
      }
      await widget.storage.setActiveServerUrl(target);
      if (!mounted) return;
      await _reload(ping: false);
      setState(() => _status[target] = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Переключено на $target')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addUrl() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Добавить запасной адрес'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: 'https://backup.example.com:8443',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Адрес того же сервера (другой домен/порт, reverse proxy).',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (res == null || res.isEmpty || !mounted) return;
    final added = await widget.storage.addBackupServerUrl(res);
    if (!added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Адрес не добавлен (уже есть или совпадает с основным)')),
      );
    }
    if (mounted) await _reload();
  }

  Future<String?> _pickBackup(String title) async {
    if (_backups.isEmpty) return null;
    if (_backups.length == 1) return _backups.first;
    return showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(title),
        children: [
          for (final u in _backups)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, u),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(u),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _editUrl() async {
    final target = await _pickBackup('Изменить запасной адрес');
    if (target == null || !mounted) return;
    final ctrl = TextEditingController(text: target);
    final res = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Изменить запасной адрес'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'https://backup.example.com',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (res == null || res.isEmpty || !mounted) return;
    await widget.storage.updateBackupServerUrl(target, res);
    if (mounted) await _reload();
  }

  Future<void> _deleteUrl() async {
    final target = await _pickBackup('Удалить запасной адрес');
    if (target == null || !mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Удалить запасной адрес?'),
        content: Text(target),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF3B30),
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await widget.storage.removeBackupServerUrl(target);
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final urls = _urls();
    final active = _activeOrPrimary();
    final hasBackups = _backups.isNotEmpty;

    return AlertDialog(
      title: const Text('Адреса сервера'),
      content: SizedBox(
        width: double.maxFinite,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (urls.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Нет адресов'),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: urls.length,
                        itemBuilder: (context, i) {
                          final url = urls[i];
                          final isActive = url == active;
                          final st = _status[url];
                          final isPrimary = url == _primary;
                          final label = isPrimary ? 'Основной' : 'Запасной';
                          final statusText = st == null
                              ? 'проверяется…'
                              : st
                                  ? 'доступен'
                                  : 'нет ответа';
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              isActive
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: isActive
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                            title: Text(
                              '$label${isActive ? ' ✓' : ''}',
                              style: TextStyle(
                                fontWeight: isActive
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            subtitle: Text(
                              '$url\n$statusText',
                              style: TextStyle(
                                fontSize: 12,
                                color: st == false ? Colors.orange : null,
                              ),
                            ),
                            isThreeLine: true,
                            onTap: _busy ? null : () => _switchTo(url),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _busy ? null : _addUrl,
                        icon: const Icon(Icons.add_link, size: 18),
                        label: const Text('Добавить'),
                      ),
                      if (hasBackups)
                        TextButton.icon(
                          onPressed: _busy ? null : _editUrl,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Изменить'),
                        ),
                      if (hasBackups)
                        TextButton.icon(
                          onPressed: _busy ? null : _deleteUrl,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Удалить'),
                        ),
                      TextButton.icon(
                        onPressed: _busy ? null : _pingAll,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Проверить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Нажмите на адрес, чтобы переключиться. '
                    'После смены, если сессия не восстановится, '
                    'может понадобиться повторный вход.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Закрыть'),
        ),
      ],
    );
  }
}
