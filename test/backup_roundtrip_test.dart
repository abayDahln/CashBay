import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import 'package:cashbay/core/database/app_database.dart';
import 'package:cashbay/features/settings/data/backup.dart';

void main() {
  late String path;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbRoot = await getDatabasesPath();
    await databaseFactory.setDatabasesPath(join(dbRoot, 'backup_roundtrip_test'));
    path = join(await getDatabasesPath(), 'cashbay.db');
    if (File(path).existsSync()) File(path).deleteSync();
    await AppDatabase().database;
  });

  tearDownAll(() async {
    await AppDatabase().close();
    if (File(path).existsSync()) File(path).deleteSync();
  });

  test('backup keeps transaction tags and accepts legacy backups', () async {
    final db = await AppDatabase().database;
    final txnId = await db.insert('transactions', {
      'type': 'expense',
      'amount': 25000,
      'wallet_id': 1,
      'date': '2026-01-01T00:00:00.000',
      'created_at': '2026-01-01T00:00:00.000',
      'payment_method': 'cash',
      'is_deleted': 0,
      'is_titipan': 0,
    });
    await db.insert('transaction_tags', {
      'transaction_id': txnId,
      'category_id': 1,
    });

    final backup = await exportBackup(db);
    validateBackup(backup);
    expect(backup['transaction_tags'], hasLength(1));

    await db.delete('transaction_tags');
    await db.delete('transactions');
    await restoreBackup(db, backup);
    expect(await db.query('transaction_tags'), hasLength(1));
    expect(await db.query('transactions'), hasLength(1));

    // Legacy backup without transaction_tags still imports cleanly.
    final legacy = Map<String, dynamic>.from(backup)
      ..remove('transaction_tags');
    validateBackup(legacy);
    await restoreBackup(db, legacy);
    expect(await db.query('transaction_tags'), isEmpty);
    expect(await db.query('transactions'), hasLength(1));
  });
}
