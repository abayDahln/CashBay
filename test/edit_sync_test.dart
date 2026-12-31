import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import 'package:cashbay/core/database/app_database.dart';
import 'package:cashbay/features/transactions/data/models/transaction.dart';
import 'package:cashbay/features/transactions/presentation/providers/transaction_provider.dart';

/// Editing a transaction must replace the provider list (so the dashboard
/// refreshes its totals) and must be able to clear text fields and move the
/// date in a single update.
void main() {
  late String path;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbRoot = await getDatabasesPath();
    await databaseFactory.setDatabasesPath(join(dbRoot, 'edit_sync_test'));
    path = join(await getDatabasesPath(), 'cashbay.db');
    if (File(path).existsSync()) File(path).deleteSync();
    await AppDatabase().database;
  });

  tearDownAll(() async {
    await AppDatabase().close();
  });

  test('editing replaces the list and persists cleared fields + new date', () async {
    final provider = TransactionProvider();
    await provider.addTransaction(
      Transaction(
        type: 'expense',
        amount: 25000,
        walletId: 1,
        description: 'Kopi',
        note: 'catatan lama',
        date: DateTime(2026, 4, 10, 8, 30),
        createdAt: DateTime(2026, 4, 10, 8, 30),
      ),
    );
    final before = provider.transactions;
    final tx = before.first;

    final newDate = DateTime(2026, 4, 15, 9, 0);
    final updated = Transaction(
      id: tx.id,
      type: tx.type,
      amount: 50000,
      walletId: tx.walletId,
      toWalletId: tx.toWalletId,
      categoryIds: tx.categoryIds,
      note: null,
      date: newDate,
      createdAt: tx.createdAt,
      description: null,
      paymentMethod: tx.paymentMethod,
      attachmentPath: tx.attachmentPath,
      isDeleted: tx.isDeleted,
      isTitipan: tx.isTitipan,
    );
    expect(await provider.updateTransaction(updated), isTrue);

    // New list identity so identity-based listeners (dashboard totals) refresh.
    expect(identical(provider.transactions, before), isFalse);
    final stored = await provider.getTransactionById(tx.id!);
    expect(stored, isNotNull);
    expect(stored!.amount, 50000);
    expect(stored.date, newDate);
    expect(stored.description, isNull);
    expect(stored.note, isNull);
  });
}
