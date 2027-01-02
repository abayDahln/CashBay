import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import 'package:cashbay/core/database/app_database.dart';
import 'package:cashbay/core/theme/app_theme.dart';
import 'package:cashbay/features/categories/presentation/providers/category_provider.dart';
import 'package:cashbay/features/dashboard/presentation/providers/wallet_provider.dart';
import 'package:cashbay/features/transactions/data/models/transaction.dart';
import 'package:cashbay/features/transactions/presentation/providers/transaction_provider.dart';
import 'package:cashbay/features/transactions/presentation/screens/history_screen.dart';
import 'package:cashbay/l10n/app_localizations.dart';

/// Changing the wallet to E-Wallet must also update the stored payment method,
/// so the history row and detail view stop showing "Cash".
void main() {
  late String path;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('id_ID', null);
    final dbRoot = await getDatabasesPath();
    await databaseFactory.setDatabasesPath(join(dbRoot, 'edit_payment_method_test'));
    path = join(await getDatabasesPath(), 'cashbay.db');
    if (File(path).existsSync()) File(path).deleteSync();
    await AppDatabase().database;
  });

  tearDownAll(() async {
    await AppDatabase().close();
    if (File(path).existsSync()) File(path).deleteSync();
  });

  testWidgets('editing wallet updates payment method in history', (tester) async {
    final wallets = WalletProvider();
    await wallets.ensureDefaultWallets();
    final categories = CategoryProvider();
    await categories.loadCategories();
    final transactions = TransactionProvider();
    await transactions.addTransaction(
      Transaction(
        type: 'expense',
        amount: 20000,
        walletId: 1,
        paymentMethod: 'cash',
        description: 'Kopi',
        date: DateTime(2026, 3, 1, 9),
        createdAt: DateTime(2026, 3, 1, 9),
      ),
    );
    final tx = transactions.transactions.first;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: wallets),
          ChangeNotifierProvider.value(value: categories),
          ChangeNotifierProvider.value(value: transactions),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('id'),
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: const [
            L.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const HistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // History shows the method under the nominal.
    expect(find.text('Cash'), findsOneWidget);

    await tester.tap(find.text('Kopi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah Transaksi'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('E-Wallet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    final stored = await transactions.getTransactionById(tx.id!);
    expect(stored!.walletId, 2);
    expect(stored.paymentMethod, 'ewallet');
    expect(transactions.transactions.first.paymentMethod, 'ewallet');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('E-Wallet'), findsOneWidget);
    expect(find.text('Cash'), findsNothing);
  });
}
