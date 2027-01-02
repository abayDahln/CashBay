import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import 'package:cashbay/core/database/app_database.dart';
import 'package:cashbay/features/dashboard/data/repositories/wallet_repository.dart';
import 'package:cashbay/features/transactions/data/models/transaction.dart';
import 'package:cashbay/features/transactions/presentation/providers/transaction_provider.dart';

/// Flipping a transaction between income and expense must update the stored
/// type and move the wallet balance in the opposite direction.
void main() {
  late String path;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbRoot = await getDatabasesPath();
    await databaseFactory.setDatabasesPath(join(dbRoot, 'edit_type_test'));
    path = join(await getDatabasesPath(), 'cashbay.db');
    if (File(path).existsSync()) File(path).deleteSync();
    await AppDatabase().database;
  });

  tearDownAll(() async {
    await AppDatabase().close();
    if (File(path).existsSync()) File(path).deleteSync();
  });

  test('changing type flips its effect on the wallet balance', () async {
    final provider = TransactionProvider();
    final wallets = WalletRepository();
    Future<double> balance() async =>
        (await wallets.getAllWallets()).firstWhere((w) => w.id == 1).balance;

    await provider.addTransaction(
      Transaction(
        type: 'income',
        amount: 100000,
        walletId: 1,
        date: DateTime(2026, 3, 1),
        createdAt: DateTime(2026, 3, 1),
      ),
    );
    expect(await balance(), 100000);

    final tx = provider.transactions.first;
    expect(await provider.updateTransaction(tx.copyWith(type: 'expense')), isTrue);
    expect(await balance(), -100000);

    final stored = await provider.getTransactionById(tx.id!);
    expect(stored!.type, 'expense');
    expect(provider.transactions.first.type, 'expense');
  });
}
