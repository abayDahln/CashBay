import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../data/models/debt.dart';
import '../../data/models/debt_payment.dart';
import '../providers/debt_provider.dart';
import '../../../dashboard/presentation/providers/wallet_provider.dart';
import '../../../transactions/presentation/providers/transaction_provider.dart';
import 'debts_screen.dart' show DebtStatusBadge, titipanProgressColor;
import '../../../../l10n/app_localizations.dart';

class DebtDetailScreen extends StatefulWidget {
  final Debt debt;

  const DebtDetailScreen({super.key, required this.debt});

  @override
  State<DebtDetailScreen> createState() => _DebtDetailScreenState();
}

class _DebtDetailScreenState extends State<DebtDetailScreen> {
  late Debt _debt;
  List<DebtPayment> _payments = [];

  bool get isDebt => _debt.type == 'debt';

  double get _paidRatio => _debt.amount > 0
      ? ((_debt.amount - _debt.remainingAmount) / _debt.amount).clamp(0.0, 1.0)
      : 0.0;

  @override
  void initState() {
    super.initState();
    _debt = widget.debt;
    _loadPayments();
    final walletProvider = context.read<WalletProvider>();
    if (walletProvider.wallets.isEmpty) walletProvider.loadWallets();
  }

  Future<void> _loadPayments() async {
    final provider = context.read<DebtProvider>();
    await provider.loadDebtPayments(_debt.id!);
    if (mounted) {
      setState(() {
        _payments = List.of(provider.selectedDebtPayments);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Scaffold(
      appBar: CashBayAppBar(
        title: isDebt ? t.detailTitipan : t.detailTitipanOrang,
        actions: [
          IconButton(
            tooltip: t.editTitipanAmount,
            icon: const Icon(Icons.edit_outlined),
            onPressed: _editOpeningLeg,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedListItem(index: 0, child: _buildSummaryCard()),
            const SizedBox(height: 16),
            AnimatedListItem(index: 1, child: _buildInfoCard()),
            const SizedBox(height: 16),
            AnimatedListItem(index: 2, child: _buildPaymentSection()),
          ],
        ),
      ),
      bottomNavigationBar: _debt.status == 'active'
          ? _buildAddPaymentBar()
          : null,
    );
  }

  Widget _buildSummaryCard() {
    final t = L.of(context);
    final paid = _debt.amount - _debt.remainingAmount;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final finance = FinanceColors.of(context);
    final accent = finance.titipan;

    return AppCard(
      variant: AppCardVariant.outlined,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.06),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  isDebt ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  _debt.personName,
                  style: textTheme.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              DebtStatusBadge(isPaid: _debt.status == 'paid'),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            t.remaining,
            style: textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: NominalText(
              amount: _debt.remainingAmount,
              symbolColor: accent,
              style: textTheme.headlineMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: _paidRatio),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  color: titipanProgressColor(value, finance, scheme),
                  borderRadius: BorderRadius.circular(4),
                  semanticsLabel: t.progressPayment,
                  semanticsValue: '${(value * 100).round()}%',
                ),
                const SizedBox(height: 8),
                Text(
                  '${(value * 100).toStringAsFixed(0)}% ${isDebt ? t.paid : t.received}',
                  style: textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: scheme.outlineVariant),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSummaryItem(
                  isDebt ? t.totalTitipan : t.totalTitipanOrang,
                  CurrencyFormatter.format(_debt.amount),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildSummaryItem(
                  isDebt ? t.hasPaid : t.hasReceived,
                  CurrencyFormatter.format(paid),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: textTheme.titleMedium),
        ),
      ],
    );
  }

  Widget _buildInfoCard() {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final wallet = context
        .watch<WalletProvider>()
        .wallets
        .where((w) => w.id == _debt.walletId)
        .firstOrNull;

    final rows = <Widget>[
      _buildInfoRow(
        Icons.calendar_today_outlined,
        t.date,
        DateFormatter.formatDate(_debt.date),
      ),
      if (_debt.dueDate != null)
        _buildInfoRow(
          Icons.event_outlined,
          t.dueDateLabel,
          DateFormatter.formatDate(_debt.dueDate!),
        ),
      if (wallet != null)
        _buildInfoRow(
          Icons.account_balance_wallet_outlined,
          t.wallet,
          wallet.name,
        ),
      if (_debt.note?.isNotEmpty == true)
        _buildInfoRow(Icons.notes_outlined, t.note, _debt.note!),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel(t.information),
        AppCard(
          variant: AppCardVariant.outlined,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, indent: 56, color: scheme.outlineVariant),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget _buildInfoRow(IconData icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(icon, size: 24, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: text.bodyMedium?.copyWith(color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentSection() {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (_payments.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionLabel(t.returnHistory),
          AppCard(
            variant: AppCardVariant.outlined,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.history, size: 40, color: scheme.onSurfaceVariant),
                const SizedBox(height: 8),
                Text(
                  t.noReturnHistory,
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel(t.returnHistory),
        AppCard(
          variant: AppCardVariant.outlined,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final entry in _payments.asMap().entries) ...[
                if (entry.key > 0)
                  Divider(
                    height: 1,
                    indent: 72,
                    endIndent: 16,
                    color: scheme.outlineVariant,
                  ),
                AnimatedListItem(
                  index: entry.key,
                  child: _buildPaymentTile(entry.value),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentTile(DebtPayment payment) {
    final scheme = Theme.of(context).colorScheme;
    final finance = FinanceColors.of(context);
    final wallet = context
        .read<WalletProvider>()
        .wallets
        .where((w) => w.id == payment.walletId)
        .firstOrNull;

    return ListTile(
      onTap: () => _editReturnLeg(payment),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: finance.titipan.withValues(alpha: 0.06),
          border: Border.all(
            color: finance.titipan.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Icon(
          isDebt ? Icons.arrow_downward : Icons.arrow_upward,
          size: 20,
          color: finance.titipan,
        ),
      ),
      title: Text(
        CurrencyFormatter.format(payment.amount),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          DateFormatter.formatDate(payment.date),
          if (wallet != null) wallet.name,
        ].join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: const Icon(Icons.edit_outlined, size: 18),
    );
  }

  Widget _buildAddPaymentBar() {
    final t = L.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          onPressed: _showAddPaymentDialog,
          icon: const Icon(Icons.add),
          label: Text(isDebt ? t.receiveReturn : t.returnMoney),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
      ),
    );
  }

  Future<void> _showAddPaymentDialog() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _AddPaymentSheet(debt: _debt),
    );
    if (saved != true || !mounted) return;

    final provider = context.read<DebtProvider>();
    await _loadPayments();
    if (!mounted) return;
    final updated = [
      ...provider.debts,
      ...provider.receivables,
    ].where((d) => d.id == _debt.id).firstOrNull;
    if (updated != null) setState(() => _debt = updated);
    // A return leg inserts a transaction; keep the cached transaction list
    // in sync so History and dashboard recents show it immediately.
    await context.read<TransactionProvider>().loadTransactions(limit: 10);
    if (!mounted) return;
    ToastWidget.success(context, L.of(context).returnRecorded);
  }

  Future<void> _editOpeningLeg() async {
    final t = L.of(context);
    final result = await showModalBottomSheet<_EditLegResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _EditLegSheet(
        title: t.editTitipanAmountTitle,
        initialAmount: _debt.amount,
        initialWalletId: _debt.walletId,
        hint: t.currentRemaining(
          CurrencyFormatter.format(_debt.remainingAmount),
        ),
      ),
    );
    if (result == null || !mounted) return;

    final provider = context.read<DebtProvider>();
    final error = await provider.updateOpeningLeg(
      debt: _debt,
      newAmount: result.amount,
      newWalletId: result.walletId,
      l10n: L.of(context),
    );
    if (!mounted) return;
    if (error != null) {
      ToastWidget.error(context, error);
      return;
    }
    await _reloadDebt();
    if (!mounted) return;
    await context.read<WalletProvider>().refreshBalances();
    if (!mounted) return;
    await context.read<TransactionProvider>().loadTransactions(limit: 10);
    if (mounted) {
      ToastWidget.success(context, L.of(context).titipanAmountUpdated);
    }
  }

  Future<void> _editReturnLeg(DebtPayment payment) async {
    final t = L.of(context);
    final result = await showModalBottomSheet<_EditLegResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _EditLegSheet(
        title: t.editReturnTitle,
        initialAmount: payment.amount,
        initialWalletId: payment.walletId,
        hint: t.maxReturn(
          CurrencyFormatter.format(
            _debt.amount -
                (_debt.amount - _debt.remainingAmount - payment.amount),
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;

    final provider = context.read<DebtProvider>();
    final error = await provider.updateReturnLeg(
      debt: _debt,
      payment: payment,
      newAmount: result.amount,
      newWalletId: result.walletId,
      l10n: L.of(context),
    );
    if (!mounted) return;
    if (error != null) {
      ToastWidget.error(context, error);
      return;
    }
    await _loadPayments();
    await _reloadDebt();
    if (!mounted) return;
    await context.read<WalletProvider>().refreshBalances();
    if (!mounted) return;
    await context.read<TransactionProvider>().loadTransactions(limit: 10);
    if (mounted) ToastWidget.success(context, L.of(context).returnUpdated);
  }

  Future<void> _reloadDebt() async {
    final provider = context.read<DebtProvider>();
    await provider.loadAllDebts();
    final updated = [
      ...provider.debts,
      ...provider.receivables,
    ].where((d) => d.id == _debt.id).firstOrNull;
    if (updated != null && mounted) setState(() => _debt = updated);
  }
}

/// Amount + wallet picked from an edit-leg sheet.
class _EditLegResult {
  final double amount;
  final int walletId;
  _EditLegResult(this.amount, this.walletId);
}

/// Bottom sheet to change the amount and wallet of a titipan leg.
class _EditLegSheet extends StatefulWidget {
  final String title;
  final double initialAmount;
  final int initialWalletId;
  final String hint;
  const _EditLegSheet({
    required this.title,
    required this.initialAmount,
    required this.initialWalletId,
    required this.hint,
  });

  @override
  State<_EditLegSheet> createState() => _EditLegSheetState();
}

class _EditLegSheetState extends State<_EditLegSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late int? _walletId;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: RupiahInputFormatter.formatValue(widget.initialAmount),
    );
    _walletId = widget.initialWalletId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_submitted) setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _EditLegResult(
        InputValidation.parseAmount(_amountController.text)!,
        _walletId!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: text.titleLarge),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                decoration: InputDecoration(
                  labelText: t.amount,
                  prefixText: 'Rp ',
                  hintText: '0',
                  helperText: widget.hint,
                  helperMaxLines: 2,
                  errorMaxLines: 2,
                ),
                validator: (v) =>
                    InputValidation.amountInRange(v, l10n: L.of(context)),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _walletId,
                isExpanded: true,
                items: [
                  for (final w in context.watch<WalletProvider>().wallets)
                    DropdownMenuItem(
                      value: w.id,
                      child: Text(
                        w.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _walletId = v),
                decoration: InputDecoration(
                  labelText: t.wallet,
                  prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                ),
                validator: (v) => v == null ? t.chooseWallet : null,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(t.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet form for recording an installment. Pops `true` on success.
class _AddPaymentSheet extends StatefulWidget {
  final Debt debt;
  const _AddPaymentSheet({required this.debt});

  @override
  State<_AddPaymentSheet> createState() => _AddPaymentSheetState();
}

class _AddPaymentSheetState extends State<_AddPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  late DateTime _selectedDate;
  int? _walletId;
  bool _submitted = false;
  bool _isSaving = false;

  Debt get _debt => widget.debt;
  bool get _isDebt => _debt.type == 'debt';

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    // Preselect the wallet the debt was recorded with, if it still exists.
    final wallets = context.read<WalletProvider>().wallets;
    if (wallets.any((w) => w.id == _debt.walletId)) _walletId = _debt.walletId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String? _validateAmount(String? v) {
    // Only the remaining titipan caps the amount. Wallet balance is not a
    // limit: a titipan can be settled from the titipan money itself, so a
    // wallet may legitimately go negative here.
    return InputValidation.amountInRange(
      v,
      max: _debt.remainingAmount,
      l10n: L.of(context),
      maxMessage: L
          .of(context)
          .exceedsRemaining(CurrencyFormatter.format(_debt.remainingAmount)),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final debtDay = DateTime(_debt.date.year, _debt.date.month, _debt.date.day);
    final first = debtDay.isAfter(today) ? today : debtDay;
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(first) ? first : _selectedDate,
      firstDate: first,
      lastDate: now,
      helpText: L.of(context).returnDate,
    );
    if (date != null && mounted) setState(() => _selectedDate = date);
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final provider = context.read<DebtProvider>();
    final walletProvider = context.read<WalletProvider>();
    final success = await provider.addPayment(
      DebtPayment(
        debtId: _debt.id!,
        amount: InputValidation.parseAmount(_amountController.text)!,
        walletId: _walletId!,
        date: _selectedDate,
      ),
    );
    if (!mounted) return;

    if (success) {
      await walletProvider.loadWallets();
      if (!mounted) return;
      Navigator.pop(context, true);
    } else {
      setState(() => _isSaving = false);
      ToastWidget.error(
        context,
        L.of(context).saveFailedDetail(provider.error ?? 'terjadi kesalahan'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wallets = context.watch<WalletProvider>().wallets;
    final remaining = CurrencyFormatter.format(_debt.remainingAmount);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: FinanceColors.of(
                        context,
                      ).titipan.withValues(alpha: 0.06),
                      border: Border.all(
                        color: FinanceColors.of(
                          context,
                        ).titipan.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      _isDebt ? Icons.arrow_downward : Icons.arrow_upward,
                      size: 20,
                      color: FinanceColors.of(context).titipan,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      _isDebt ? t.receiveReturn : t.returnMoney,
                      style: textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _amountController,
                autofocus: true,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [RupiahInputFormatter()],
                decoration: InputDecoration(
                  labelText: t.amountLabel,
                  prefixText: 'Rp ',
                  hintText: '0',
                  helperText: t.remainingTitipan(remaining),
                  helperMaxLines: 2,
                  errorMaxLines: 2,
                ),
                validator: _validateAmount,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () => _amountController.text =
                          RupiahInputFormatter.formatValue(
                            _debt.remainingAmount,
                          ),
                icon: const Icon(Icons.done_all, size: 18),
                label: Text(t.payOff(remaining)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _walletId,
                isExpanded: true,
                items: [
                  for (final w in wallets)
                    DropdownMenuItem(
                      value: w.id,
                      child: Text(
                        w.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _walletId = v),
                decoration: InputDecoration(
                  labelText: _isDebt ? t.walletIn : t.walletOut,
                  prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                ),
                validator: (v) => v == null ? t.chooseWallet : null,
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _isSaving ? null : _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: t.date,
                    prefixIcon: const Icon(Icons.calendar_today_outlined),
                    suffixIcon: Icon(
                      Icons.arrow_drop_down,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  child: Text(
                    DateFormatter.formatDate(_selectedDate),
                    style: textTheme.bodyLarge,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSaving ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: _isSaving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
