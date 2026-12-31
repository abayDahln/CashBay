import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

import 'package:cashbay/core/database/app_database.dart';
import 'package:cashbay/core/widgets/suggestion_field.dart';
import 'package:cashbay/features/debts/data/repositories/debt_repository.dart';
import 'package:cashbay/features/transactions/data/models/transaction.dart';
import 'package:cashbay/features/transactions/data/repositories/transaction_repository.dart';

void main() {
  group('filterSuggestions', () {
    test('is case-insensitive and keeps candidate order', () {
      final result = filterSuggestions([
        'Gaji Bulanan',
        'Gaji',
        'gaji sampingan',
        'Bonus',
      ], 'GA');
      expect(result, ['Gaji Bulanan', 'Gaji', 'gaji sampingan']);
    });

    test('prefix matches rank before substring matches', () {
      final result = filterSuggestions([
        'Bayar Listrik',
        'Listrik Rumah',
        'Token Listrik',
      ], 'lis');
      expect(result, ['Listrik Rumah', 'Bayar Listrik', 'Token Listrik']);
    });

    test('drops exact match and hides when nothing matches', () {
      expect(filterSuggestions(['Gaji'], 'gaji'), isEmpty);
      expect(filterSuggestions(['Gaji'], 'zzz'), isEmpty);
      expect(filterSuggestions(['Gaji'], ''), isEmpty);
    });
  });

  testWidgets('suggestion panel hugs its items and fills the field on tap', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SuggestionField(
              controller: controller,
              suggestions: const ['Belanja bulanan', 'Belanja online'],
              decoration: const InputDecoration(labelText: 'Nama Transaksi'),
              maxLength: 200,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'ja');
    await tester.pump();

    expect(find.text('Belanja bulanan'), findsOneWidget);
    expect(find.text('Belanja online'), findsOneWidget);
    // Panel is only as tall as its two rows, not the whole screen.
    final secondRowBottom = tester
        .getBottomLeft(find.text('Belanja online'))
        .dy;
    expect(secondRowBottom, lessThan(200));

    await tester.tap(find.text('Belanja online'));
    await tester.pump();
    expect(controller.text, 'Belanja online');
    expect(find.text('Belanja bulanan'), findsNothing);
  });

  group('repository suggestions', () {
    late String path;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dbRoot = await getDatabasesPath();
      await databaseFactory.setDatabasesPath(join(dbRoot, 'suggestions_test'));
      path = join(await getDatabasesPath(), 'cashbay.db');
      if (File(path).existsSync()) File(path).deleteSync();
      await AppDatabase().database;
    });

    tearDownAll(() async {
      await AppDatabase().close();
    });

    test('descriptions are unique, newest first, case-insensitive', () async {
      final repo = TransactionRepository();
      final now = DateTime(2026, 5, 1);
      for (final (desc, day) in [
        ('Gaji Lama', 1),
        ('gaji lama', 5),
        ('Gaji Baru', 3),
        ('Bonus', 4),
      ]) {
        await repo.insertTransaction(
          Transaction(
            type: 'income',
            amount: 100000,
            walletId: 1,
            description: desc,
            date: DateTime(now.year, now.month, day),
            createdAt: DateTime(now.year, now.month, day),
          ),
        );
      }
      final values = await repo.getRecentDescriptions('income');
      expect(values, ['gaji lama', 'Bonus', 'Gaji Baru']);
    });

    test('titipan bill and person names are loaded newest first', () async {
      final repo = DebtRepository();
      final db = await AppDatabase().database;
      for (final (bill, person, type, day) in [
        ('Listrik', 'Budi', 'debt', 1),
        ('Air', 'Andi', 'debt', 3),
        ('Listrik', 'Budi', 'debt', 4),
        ('Sewa', 'Citra', 'receivable', 2),
      ]) {
        await db.insert('debts', {
          'type': type,
          'person_name': person,
          'amount': 1000,
          'remaining_amount': 1000,
          'wallet_id': 1,
          'status': 'active',
          'date': DateTime(2026, 6, day).toIso8601String(),
          'bill_name': bill,
        });
      }
      expect(await repo.getRecentBillNames(), ['Listrik', 'Air', 'Sewa']);
      expect(await repo.getRecentPersonNames('debt'), ['Budi', 'Andi']);
      expect(await repo.getRecentPersonNames('receivable'), ['Citra']);
    });
  });
}
