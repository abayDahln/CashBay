import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/settings/data/backup.dart';
import '../database/app_database.dart';

/// Copies the whole database into a JSON file in a user-visible folder, at most
/// once a day. The file is a plain export: deleting it never touches app data,
/// and it survives uninstalling the app.
///
/// Android uses the Storage Access Framework (the folder is picked once and the
/// grant is remembered); desktop writes straight to Documents/CashBay.
class AutoBackupService {
  static const _channel = MethodChannel('cashbay/backup');
  static const _enabledKey = 'auto_backup_enabled';
  static const _lastKey = 'auto_backup_last_at';
  static const _treeKey = 'auto_backup_tree_uri';
  static const _folderKey = 'auto_backup_folder';
  static const _interval = Duration(hours: 24);

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<bool> isEnabled() async => (await _prefs).getBool(_enabledKey) ?? false;

  Future<void> setEnabled(bool value) async =>
      (await _prefs).setBool(_enabledKey, value);

  Future<DateTime?> lastBackupAt() async {
    final raw = (await _prefs).getString(_lastKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// Destination folder shown in Settings; null when none is chosen yet.
  Future<String?> folderLabel() async {
    if (Platform.isAndroid) return (await _prefs).getString(_folderKey);
    return p.join((await getApplicationDocumentsDirectory()).path, 'CashBay');
  }

  /// Android only: asks for a folder and persists the write permission.
  Future<String?> chooseFolder() async {
    if (!Platform.isAndroid) return folderLabel();
    final picked = await _channel.invokeMapMethod<String, dynamic>(
      'pickDirectory',
    );
    if (picked == null) return null;
    final prefs = await _prefs;
    await prefs.setString(_treeKey, '${picked['uri']}');
    await prefs.setString(_folderKey, '${picked['name']}');
    return '${picked['name']}';
  }

  /// Writes one fresh backup file. Returns where it was stored, or null when
  /// the backup cannot run (Android folder not chosen yet).
  Future<String?> backupNow() async {
    final db = await AppDatabase().database;
    final data = await exportBackup(db);
    final json = const JsonEncoder.withIndent('  ').convert(data);
    final now = DateTime.now();
    final name =
        'cashbay_backup_${now.year.toString().padLeft(4, '0')}'
        '-${now.month.toString().padLeft(2, '0')}'
        '-${now.day.toString().padLeft(2, '0')}'
        '_${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}.json';

    final String location;
    if (Platform.isAndroid) {
      final prefs = await _prefs;
      final tree = prefs.getString(_treeKey);
      if (tree == null) return null;
      await _channel.invokeMethod<String>('writeBackup', {
        'treeUri': tree,
        'name': name,
        'content': json,
      });
      final label = prefs.getString(_folderKey);
      location = label == null ? name : '$label/$name';
    } else {
      final dir = Directory(
        p.join((await getApplicationDocumentsDirectory()).path, 'CashBay'),
      );
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, name));
      await file.writeAsString(json);
      location = file.path;
    }

    await (await _prefs).setString(_lastKey, now.toIso8601String());
    return location;
  }

  /// Backs up when enabled and the newest file is over a day old. Best-effort:
  /// a failure must never interfere with app startup.
  Future<void> runIfDue() async {
    if (!await isEnabled()) return;
    final last = await lastBackupAt();
    if (last != null && DateTime.now().difference(last) < _interval) return;
    try {
      await backupNow();
    } catch (_) {}
  }
}
