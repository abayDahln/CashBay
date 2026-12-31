import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/utils/formatters.dart'
    show
        CurrencyFormatter,
        DateFormatter,
        InputValidation,
        RupiahInputFormatter;
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../../debts/data/models/debt.dart';
import '../../../debts/data/repositories/debt_repository.dart';
import '../providers/transaction_provider.dart';
import '../../../debts/presentation/providers/debt_provider.dart';
import '../../../dashboard/data/models/wallet.dart';
import '../../../dashboard/presentation/providers/wallet_provider.dart';
import '../../../categories/presentation/providers/category_provider.dart';
import '../../../../l10n/app_localizations.dart';

enum DueDatePreset { days3, week1, weeks2, month1, months3, year1, custom }

DateTime _calculateDueDate(DateTime from, DueDatePreset preset) {
  switch (preset) {
    case DueDatePreset.days3:
      return from.add(const Duration(days: 3));
    case DueDatePreset.week1:
      return from.add(const Duration(days: 7));
    case DueDatePreset.weeks2:
      return from.add(const Duration(days: 14));
    case DueDatePreset.month1:
      return DateTime(from.year, from.month + 1, from.day);
    case DueDatePreset.months3:
      return DateTime(from.year, from.month + 3, from.day);
    case DueDatePreset.year1:
      return DateTime(from.year + 1, from.month, from.day);
    case DueDatePreset.custom:
      return from;
  }
}

class AddTransactionScreen extends StatefulWidget {
  /// Which type chip is preselected ('income' | 'expense' | 'tagihan' |
  /// 'transfer'). Defaults to 'expense'.
  final String initialType;

  /// Which titipan direction is preselected ('debt' | 'receivable') when
  /// [initialType] is 'tagihan'. Defaults to 'debt'.
  final String initialDebtDirection;

  const AddTransactionScreen({
    super.key,
    this.initialType = 'expense',
    this.initialDebtDirection = 'debt',
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _personNameController = TextEditingController();
  final _billNameController = TextEditingController();
  final _typeScrollController = ScrollController();

  String _transactionType = 'expense';
  String _debtDirection = 'debt';
  String _paymentMethod = 'cash';
  final Set<int> _selectedCategoryIds = {};
  DateTime _selectedDate = DateTime.now();
  DueDatePreset _duePreset = DueDatePreset.custom;
  DateTime _dueDate = DateTime.now();

  bool _isLoading = false;
  bool _submitted = false;
  String? _attachmentPath;
  final ImagePicker _picker = ImagePicker();

  // History-based input suggestions, loaded once when the screen opens.
  List<String> _incomeDescriptions = const [];
  List<String> _expenseDescriptions = const [];
  List<String> _transferDescriptions = const [];
  List<String> _billNames = const [];
  List<String> _debtPersonNames = const [];
  List<String> _receivablePersonNames = const [];

  bool get _isTagihan => _transactionType == 'tagihan';
  bool get _isTransfer => _transactionType == 'transfer';
  String get _destinationWallet =>
      _paymentMethod == 'cash' ? 'ewallet' : 'cash';

  static String _walletLabel(L t, String type) =>
      type == 'cash' ? t.cash : t.ewallet;

  @override
  void initState() {
    super.initState();
    _transactionType = widget.initialType;
    _debtDirection = widget.initialDebtDirection;
    _loadData();
  }

  Future<void> _loadData() async {
    final walletProvider = context.read<WalletProvider>();
    final categoryProvider = context.read<CategoryProvider>();

    await walletProvider.loadWallets();
    await walletProvider.ensureDefaultWallets();
    if (categoryProvider.incomeCategories.isEmpty &&
        categoryProvider.expenseCategories.isEmpty) {
      await categoryProvider.loadCategories();
    }
    await _loadSuggestions();
  }

  Future<void> _loadSuggestions() async {
    final txnRepo = TransactionRepository();
    final debtRepo = DebtRepository();
    final results = await Future.wait([
      txnRepo.getRecentDescriptions('income'),
      txnRepo.getRecentDescriptions('expense'),
      txnRepo.getRecentDescriptions('transfer'),
      debtRepo.getRecentBillNames(),
      debtRepo.getRecentPersonNames('debt'),
      debtRepo.getRecentPersonNames('receivable'),
    ]);
    if (!mounted) return;
    setState(() {
      _incomeDescriptions = results[0];
      _expenseDescriptions = results[1];
      _transferDescriptions = results[2];
      _billNames = results[3];
      _debtPersonNames = results[4];
      _receivablePersonNames = results[5];
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _descriptionController.dispose();
    _personNameController.dispose();
    _billNameController.dispose();
    _typeScrollController.dispose();
    super.dispose();
  }

  /// Raw value of the amount field, 0 when empty.
  double get _amountValue =>
      InputValidation.parseAmount(_amountController.text) ?? 0;

  void _setAmount(double value) {
    // Quick-amount chips add to the current value, which can overshoot the
    // validated limit, so clamp before it reaches the field.
    final formatted = RupiahInputFormatter.formatValue(
      value.clamp(0, InputValidation.maxAmount),
    );
    _amountController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    setState(() {});
  }

  Wallet? _walletOfType(List<Wallet> wallets, String type) =>
      wallets.where((w) => w.type == type).firstOrNull;

  String? _validateAmount(String? v) {
    final t = L.of(context);
    if (_isTransfer) {
      final wallets = context.read<WalletProvider>().wallets;
      final source = _walletOfType(wallets, _paymentMethod);
      if (source != null) {
        return InputValidation.amountInRange(
          v,
          max: source.balance,
          maxMessage: t.transferExceedsBalance(
            CurrencyFormatter.format(source.balance),
          ),
          l10n: t,
        );
      }
    }
    return InputValidation.amountInRange(v, l10n: t);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Scaffold(
      appBar: CashBayAppBar(title: t.addTransaction),
      body: Consumer3<WalletProvider, CategoryProvider, DebtProvider>(
        builder: (context, walletProvider, categoryProvider, debtProvider, _) {
          final wallets = walletProvider.wallets;
          return Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAnimatedField(0, _buildTypeSelector()),
                  const SizedBox(height: 24),
                  _buildInsetGroup(t.detailMain, [
                    _buildAmountField(wallets),
                    const SizedBox(height: 16),
                    if (_isTagihan) ...[
                      _buildDebtDirectionSelector(),
                      const SizedBox(height: 16),
                      _buildBillNameField(),
                      const SizedBox(height: 8),
                      _buildPersonNameField(),
                      const SizedBox(height: 8),
                      _buildDueDatePresets(),
                    ] else if (_isTransfer) ...[
                      _buildTransferSelector(),
                      const SizedBox(height: 16),
                      _buildDescriptionField(),
                    ] else ...[
                      _buildDescriptionField(),
                    ],
                  ]),
                  const SizedBox(height: 24),
                  _buildInsetGroup(t.fundAndTime, [
                    if (!_isTransfer) ...[
                      _buildPaymentMethod(wallets),
                      const SizedBox(height: 16),
                    ],
                    _buildDatePicker(),
                  ]),
                  const SizedBox(height: 24),
                  _buildInsetGroup(t.notesAndAttachment, [
                    if (!_isTagihan && !_isTransfer) ...[
                      _buildCategoryPicker(categoryProvider),
                      const SizedBox(height: 16),
                    ],
                    _buildNoteField(),
                    const SizedBox(height: 8),
                    _buildPhotoPicker(),
                  ]),
                ],
              ),
            ),
          );
        },
      ),
      // Pinned save button as a bottom bar so SnackBars/FAB dock above it.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: _buildSubmitButton(),
        ),
      ),
    );
  }

  Widget _buildInsetGroup(String label, List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: scheme.primary),
          ),
        ),
        AppCard(
          variant: AppCardVariant.outlined,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedField(int index, Widget child) {
    return AnimatedListItem(
      index: index,
      slideOffset: const Offset(0, 16),
      duration: const Duration(milliseconds: 300),
      child: child,
    );
  }

  Widget _buildTypeSelector() {
    final t = L.of(context);
    final types = <(String, IconData, String)>[
      ('expense', Icons.north, t.expense),
      ('income', Icons.south, t.income),
      ('tagihan', Icons.receipt_long, t.titipan),
      ('transfer', Icons.swap_horiz, t.transfer),
    ];
    final scheme = Theme.of(context).colorScheme;
    // Horizontally scrollable so all four fit on 360dp / large text scale.
    // Edge fades hint at more items; each side hides at its scroll end.
    return AnimatedBuilder(
      animation: _typeScrollController,
      builder: (context, _) {
        final position = _typeScrollController.hasClients
            ? _typeScrollController.position
            : null;
        final showLeft = position != null && position.pixels > 0;
        final showRight =
            position != null && position.pixels < position.maxScrollExtent;
        return Stack(
          children: [
            SingleChildScrollView(
              controller: _typeScrollController,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (value, icon, label) in types)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(icon, size: 18),
                        showCheckmark: false,
                        label: Text(label),
                        selected: _transactionType == value,
                        onSelected: (_) =>
                            setState(() => _transactionType = value),
                      ),
                    ),
                ],
              ),
            ),
            _edgeFade(scheme.surface, Alignment.centerLeft, showLeft),
            _edgeFade(scheme.surface, Alignment.centerRight, showRight),
          ],
        );
      },
    );
  }

  Widget _edgeFade(Color color, Alignment alignment, bool visible) {
    final isLeft = alignment == Alignment.centerLeft;
    return Positioned(
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      top: 0,
      bottom: 0,
      width: 32,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 150),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: isLeft ? Alignment.centerLeft : Alignment.centerRight,
                end: isLeft ? Alignment.centerRight : Alignment.centerLeft,
                colors: [color, color.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDebtDirectionSelector() {
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.titipanDirection, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'debt',
                icon: const Icon(Icons.north),
                label: Text(
                  t.titipanSaya,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: 'receivable',
                icon: const Icon(Icons.south),
                label: Text(
                  t.titipanOrang,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {_debtDirection},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
            ),
            onSelectionChanged: (s) => setState(() => _debtDirection = s.first),
          ),
        ),
      ],
    );
  }

  Widget _buildAmountField(List<Wallet> wallets) {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hasValue = _amountValue > 0;
    // Quick-add chips scroll horizontally; in transfer mode "All" (moves the
    // whole source-wallet balance) replaces +200rb at the end.
    const quickAmounts = <int>[
      500,
      1000,
      2000,
      5000,
      10000,
      20000,
      50000,
      100000,
    ];
    final source = _isTransfer ? _walletOfType(wallets, _paymentMethod) : null;
    final canUseAll = source != null && source.balance > 0;
    return Column(
      children: [
        TextFormField(
          controller: _amountController,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [RupiahInputFormatter()],
          onChanged: (_) => setState(() {}),
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            labelText: t.amountTransaction,
            prefixText: 'Rp ',
            prefixStyle: text.headlineSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
            suffixIcon: hasValue
                ? IconButton(
                    tooltip: t.clearAmount,
                    icon: const Icon(Icons.cancel),
                    onPressed: () => _setAmount(0),
                  )
                : null,
            errorMaxLines: 2,
          ),
          validator: _validateAmount,
        ),
        if (_isTransfer && source != null) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              t.balanceLabel(CurrencyFormatter.format(source.balance)),
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final amount in quickAmounts)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _quickAmountChip(
                    '+${CurrencyFormatter.formatShort(amount.toDouble())}',
                    () => _setAmount(_amountValue + amount),
                  ),
                ),
              _isTransfer
                  ? _quickAmountChip(
                      t.allBalance,
                      canUseAll ? () => _setAmount(source.balance) : null,
                    )
                  : _quickAmountChip(
                      '+${CurrencyFormatter.formatShort(200000)}',
                      () => _setAmount(_amountValue + 200000),
                    ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickAmountChip(String label, VoidCallback? onTap) => ChoiceChip(
    label: Text(label, maxLines: 1),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
    padding: const EdgeInsets.symmetric(horizontal: 6),
    tooltip: onTap == null ? null : label,
    selected: false,
    onSelected: onTap == null ? null : (_) => onTap(),
  );

  Widget _buildCategoryPicker(CategoryProvider provider) {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final categories = _transactionType == 'income'
        ? provider.incomeCategories
        : provider.expenseCategories;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.tagOptional,
          style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in categories)
              FilterChip(
                label: Text(category.name),
                selected: _selectedCategoryIds.contains(category.id),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _selectedCategoryIds.add(category.id!);
                  } else {
                    _selectedCategoryIds.remove(category.id);
                  }
                }),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(t.newTag),
              onPressed: () => _addCustomTag(provider),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _addCustomTag(CategoryProvider provider) async {
    final t = L.of(context);
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.newTag),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          maxLength: InputValidation.maxCategory,
          decoration: InputDecoration(
            labelText: t.tagName,
            hintText: t.tagNameHint,
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(t.save),
          ),
        ],
      ),
    );
    if (name == null || !mounted) return;

    final trimmed = name.trim();
    final err =
        InputValidation.name(
          trimmed,
          t.tagName,
          max: InputValidation.maxCategory,
          l10n: t,
        ) ??
        provider.hasCategoryNamed(trimmed, _transactionType, l10n: t);
    if (err != null) {
      ToastWidget.error(context, err);
      return;
    }

    final id = await provider.addCategory(
      name: trimmed,
      type: _transactionType,
    );
    if (id != null && mounted) {
      setState(() => _selectedCategoryIds.add(id));
    }
  }

  Widget _buildDescriptionField() {
    final t = L.of(context);
    final isIncome = _transactionType == 'income';
    final suggestions = _isTransfer
        ? _transferDescriptions
        : isIncome
        ? _incomeDescriptions
        : _expenseDescriptions;
    return SuggestionField(
      controller: _descriptionController,
      suggestions: suggestions,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      maxLength: InputValidation.maxDescription,
      decoration: InputDecoration(
        labelText: _isTransfer
            ? t.descriptionTransfer
            : isIncome
            ? t.descriptionIncome
            : t.descriptionExpense,
        hintText: _isTransfer
            ? t.descriptionHintTransfer
            : isIncome
            ? t.descriptionHintIncome
            : t.descriptionHintExpense,
        prefixIcon: const Icon(Icons.edit_note),
      ),
      validator: (v) => InputValidation.maxLength(
        v,
        t.description,
        InputValidation.maxDescription,
        l10n: t,
      ),
    );
  }

  Widget _buildTransferSelector() {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    Widget walletTile(String caption, String type, CrossAxisAlignment align) {
      return Column(
        crossAxisAlignment: align,
        children: [
          Text(
            caption,
            style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                type == 'cash' ? Icons.payments_outlined : Icons.phone_android,
                size: 18,
                color: scheme.onSurface,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _walletLabel(t, type),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: walletTile(t.from, _paymentMethod, CrossAxisAlignment.start),
        ),
        IconButton.filledTonal(
          tooltip: t.swapWallet,
          icon: const Icon(Icons.swap_horiz),
          onPressed: () => setState(() => _paymentMethod = _destinationWallet),
        ),
        Expanded(
          child: walletTile(t.to, _destinationWallet, CrossAxisAlignment.end),
        ),
      ],
    );
  }

  Widget _buildPaymentMethod(List<Wallet> wallets) {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final selected = _walletOfType(wallets, _paymentMethod);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isTagihan
              ? t.paymentMethod
              : _transactionType == 'income'
              ? t.destinationFund
              : t.sourceFund,
          style: text.labelLarge,
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'cash',
                icon: const Icon(Icons.payments_outlined),
                label: Text(
                  t.cash,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: 'ewallet',
                icon: const Icon(Icons.phone_android),
                label: Text(
                  t.ewallet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {_paymentMethod},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
            ),
            onSelectionChanged: (s) => setState(() => _paymentMethod = s.first),
          ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              t.balanceLabel(CurrencyFormatter.format(selected.balance)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBillNameField() {
    final t = L.of(context);
    return SuggestionField(
      controller: _billNameController,
      suggestions: _billNames,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      maxLength: InputValidation.maxBillName,
      decoration: InputDecoration(
        labelText: t.titipanName,
        hintText: t.titipanNameHint,
        prefixIcon: const Icon(Icons.description_outlined),
      ),
      validator: (v) => InputValidation.maxLength(
        v,
        t.titipanName,
        InputValidation.maxBillName,
        l10n: t,
      ),
    );
  }

  Widget _buildPersonNameField() {
    final t = L.of(context);
    final isDebt = _debtDirection == 'debt';
    return SuggestionField(
      controller: _personNameController,
      suggestions: isDebt ? _debtPersonNames : _receivablePersonNames,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      maxLength: InputValidation.maxPersonName,
      decoration: InputDecoration(
        labelText: isDebt ? t.titipanReceiver : t.titipanGiver,
        hintText: isDebt ? t.titipanReceiverHint : t.titipanGiverHint,
        prefixIcon: const Icon(Icons.person_outline),
      ),
      validator: (v) => InputValidation.name(
        v,
        t.nameLabel,
        max: InputValidation.maxPersonName,
        l10n: t,
      ),
    );
  }

  Widget _buildDueDatePresets() {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final presets = <(String, DueDatePreset)>[
      (t.preset3Days, DueDatePreset.days3),
      (t.preset1Week, DueDatePreset.week1),
      (t.preset2Weeks, DueDatePreset.weeks2),
      (t.preset1Month, DueDatePreset.month1),
      (t.preset3Months, DueDatePreset.months3),
      (t.preset1Year, DueDatePreset.year1),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.dueDate, style: text.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, preset) in presets) _dueDateChip(label, preset),
          ],
        ),
        const SizedBox(height: 8),
        // Exact date: full-width trigger, or the chosen date once picked.
        InkWell(
          onTap: () async {
            // The due date may not fall before the transaction date, so moving
            // the transaction date forward pushes this bound with it.
            final first = DateTime(
              _selectedDate.year,
              _selectedDate.month,
              _selectedDate.day,
            );
            final picked = await showDatePicker(
              context: context,
              initialDate: _dueDate.isBefore(first) ? first : _dueDate,
              firstDate: first,
              lastDate: DateTime(2100),
            );
            if (picked != null && mounted) {
              setState(() {
                _dueDate = picked;
                _duePreset = DueDatePreset.custom;
              });
            }
          },
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: InputDecorator(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.calendar_today),
              suffixIcon: const Icon(Icons.chevron_right),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
            ),
            child: Text(
              DateFormatter.formatDate(_dueDate),
              style: text.bodyLarge?.copyWith(
                color: _duePreset == DueDatePreset.custom
                    ? scheme.onSurface
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dueDateChip(String label, DueDatePreset preset) {
    return ChoiceChip(
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      showCheckmark: false,
      selected: _duePreset == preset,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _duePreset = preset;
            _dueDate = _calculateDueDate(_selectedDate, preset);
          });
        }
      },
    );
  }

  Widget _buildDatePicker() {
    return InkWell(
      onTap: _pickDateTime,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: L.of(context).transactionDate,
          prefixIcon: const Icon(Icons.calendar_today_outlined),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          DateFormatter.formatDateTime(_selectedDate),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }

  /// Picks the date, then the time, defaulting to now.
  Future<void> _pickDateTime() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDate),
    );
    if (!mounted) return;
    setState(() {
      _selectedDate = time == null
          ? DateTime(picked.year, picked.month, picked.day)
          : DateTime(
              picked.year,
              picked.month,
              picked.day,
              time.hour,
              time.minute,
            );
      if (_isTagihan) {
        if (_duePreset != DueDatePreset.custom) {
          _dueDate = _calculateDueDate(_selectedDate, _duePreset);
        } else if (_dueDate.isBefore(_selectedDate)) {
          // A custom due date may not fall before the transaction either.
          _dueDate = _selectedDate;
        }
      }
    });
  }

  Widget _buildNoteField() {
    final t = L.of(context);
    return TextFormField(
      controller: _noteController,
      minLines: 2,
      maxLines: 4,
      maxLength: InputValidation.maxNote,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      decoration: InputDecoration(
        labelText: t.noteOptional,
        hintText: _isTagihan ? t.noteHintTitipan : t.noteHint,
        alignLabelWithHint: true,
      ),
      validator: (v) => InputValidation.maxLength(
        v,
        t.note,
        InputValidation.maxNote,
        l10n: t,
      ),
    );
  }

  Widget _buildPhotoPicker() {
    final t = L.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.image_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.attachmentOptional,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AttachmentPicker(
          path: _attachmentPath,
          onPick: _pickImage,
          onRemove: () => setState(() => _attachmentPath = null),
          onView: _attachmentPath == null
              ? null
              : () => _openImageViewer(_attachmentPath!),
        ),
      ],
    );
  }

  void _openImageViewer(String path) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FullScreenImage(path: path),
        fullscreenDialog: true,
      ),
    );
  }

  Future<void> _pickImage(AttachmentSource source) async {
    final file = await _picker.pickImage(
      source: source == AttachmentSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 80,
    );
    if (file == null || !mounted) return;
    final err = InputValidation.imageFile(file.path, l10n: L.of(context));
    if (err != null) {
      ToastWidget.error(context, err);
      return;
    }
    setState(() => _attachmentPath = file.path);
  }

  Widget _buildSubmitButton() {
    return FilledButton(
      onPressed: _isLoading ? null : _submit,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      child: _isLoading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(L.of(context).save),
    );
  }

  String? _optionalText(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _submit() async {
    if (_isLoading) return; // prevent double submit
    FocusScope.of(context).unfocus();
    if (!_submitted) setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;

    final t = L.of(context);
    final walletProvider = context.read<WalletProvider>();
    final transactionProvider = context.read<TransactionProvider>();
    final debtProvider = context.read<DebtProvider>();
    // The list may not have finished loading (or was never loaded) — make sure.
    if (walletProvider.wallets.isEmpty) {
      await walletProvider.loadWallets();
      if (!mounted) return;
    }
    final wallet = _walletOfType(walletProvider.wallets, _paymentMethod);
    if (wallet == null) {
      ToastWidget.error(
        context,
        walletProvider.wallets.isEmpty
            ? t.walletUnavailable
            : t.walletNotFound(_walletLabel(t, _paymentMethod)),
      );
      return;
    }
    final destWallet = _isTransfer
        ? _walletOfType(walletProvider.wallets, _destinationWallet)
        : null;
    if (_isTransfer && (destWallet == null || destWallet.id == wallet.id)) {
      ToastWidget.error(context, t.walletMustDiffer);
      return;
    }

    final amount = InputValidation.parseAmount(_amountController.text)!;
    final note = _optionalText(_noteController);

    setState(() => _isLoading = true);

    bool success;

    if (_isTagihan) {
      final debtType = _debtDirection;
      // Creating a titipan moves the money and records the opening leg inside
      // DebtProvider.addDebt, so no transaction is inserted here.
      final debt = Debt(
        type: debtType,
        personName: _personNameController.text.trim(),
        amount: amount,
        remainingAmount: amount,
        walletId: wallet.id!,
        status: 'active',
        note: note,
        date: _selectedDate,
        billName: _optionalText(_billNameController),
        dueDate: _dueDate,
        reminderEnabled: true,
        paymentMethod: _paymentMethod,
        attachmentPath: _attachmentPath,
      );
      success = await debtProvider.addDebt(debt);
    } else if (_isTransfer) {
      final transaction = Transaction(
        type: 'transfer',
        amount: amount,
        walletId: wallet.id!,
        toWalletId: destWallet!.id,
        note: note,
        date: _selectedDate,
        createdAt: DateTime.now(),
        description:
            _optionalText(_descriptionController) ??
            t.transferTo(_walletLabel(t, _destinationWallet)),
        paymentMethod: _paymentMethod,
        attachmentPath: _attachmentPath,
      );
      success = await transactionProvider.addTransaction(transaction);
    } else {
      final defaultDesc = _transactionType == 'income' ? t.cashIn : t.cashOut;
      final transaction = Transaction(
        type: _transactionType,
        amount: amount,
        walletId: wallet.id!,
        categoryIds: _selectedCategoryIds.toList(),
        note: note,
        date: _selectedDate,
        createdAt: DateTime.now(),
        description: _descriptionController.text.trim().isEmpty
            ? defaultDesc
            : _descriptionController.text.trim(),
        paymentMethod: _paymentMethod,
        attachmentPath: _attachmentPath,
      );

      success = await transactionProvider.addTransaction(transaction);
    }

    if (!mounted) return;
    setState(() => _isLoading = false);
    if (success) {
      if (_isTagihan) debtProvider.loadActiveDebts();
      walletProvider.loadWallets();
      ToastWidget.success(context, t.saved);
      Navigator.pop(context, true);
    } else {
      ToastWidget.error(context, t.saveFailed);
    }
  }
}

/// Full-screen, uncropped attachment viewer with pinch-zoom.
class _FullScreenImage extends StatelessWidget {
  final String path;
  const _FullScreenImage({required this.path});

  @override
  Widget build(BuildContext context) {
    // Photo viewer intentionally uses a black backdrop regardless of theme.
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Center(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Image.file(File(path), fit: BoxFit.contain),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 8,
            child: IconButton(
              tooltip: L.of(context).back,
              color: Colors.white,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
