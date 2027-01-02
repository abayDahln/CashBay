import 'package:sqflite/sqflite.dart';

const backupTables = [
  'wallets',
  'categories',
  'transactions',
  'transaction_tags',
  'debts',
  'debt_payments',
];

// Older backups predate transaction_tags; keep them importable.
const _requiredBackupTables = [
  'wallets',
  'categories',
  'transactions',
  'debts',
  'debt_payments',
];

Future<Map<String, dynamic>> exportBackup(Database db) async {
  final data = <String, dynamic>{
    'version': 1,
    'exported_at': DateTime.now().toIso8601String(),
  };
  for (final table in backupTables) {
    data[table] = await db.query(table);
  }
  return data;
}

void validateBackup(Map<String, dynamic> data) {
  for (final table in _requiredBackupTables) {
    if (data[table] is! List) throw const FormatException();
  }
  final tags = data['transaction_tags'];
  if (tags != null && tags is! List) throw const FormatException();
}

Future<void> restoreBackup(Database db, Map<String, dynamic> data) async {
  await db.transaction((txn) async {
    await txn.delete('transaction_tags');
    await txn.delete('debt_payments');
    await txn.delete('debts');
    await txn.delete('transactions');
    await txn.delete('categories');
    await txn.delete('wallets');

    for (final table in backupTables) {
      for (final row in (data[table] as List?) ?? const []) {
        await txn.insert(table, row as Map<String, dynamic>);
      }
    }
  });
}
