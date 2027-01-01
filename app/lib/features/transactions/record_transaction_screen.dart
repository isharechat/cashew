import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/calculator_engine.dart';
import '../../core/domain/cashew_clock.dart';
import '../../core/domain/category_icon_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/category_manage_screen.dart';
import '../../core/domain/account_catalog.dart';
import '../ledgers/ledger_bound_accounts_screen.dart';
import 'record_datetime_picker_sheet.dart';
import 'record_picker_sheets.dart';

/// 1:1 Figma restoration of `02 记一笔 · 支出` (`3:275`, also 收入) and
/// `05 记一笔 · 转账` (`3:721`), supporting both new record and edit mode
/// (with type locked per `docs/design.md` §5.4).
class RecordTransactionScreen extends StatefulWidget {
  const RecordTransactionScreen({
    super.key,
    required this.controller,
    this.initialType = 'expense',
    this.initialLedgerId,
    this.initialCategoryId,
    this.initialSavingPlanId,
    this.initialAccountId,
    this.initialToAccountId,
    this.initialAmountCent,
    this.initialNote,
    this.initialBizDate,
    this.editingTransaction,
  });

  final CashewAppController controller;
  final String initialType; // 'expense' | 'income' | 'transfer'
  final String? initialLedgerId;
  final String? initialCategoryId;
  final String? initialSavingPlanId;
  final String? initialAccountId;
  final String? initialToAccountId;
  final int? initialAmountCent;
  final String? initialNote;
  final String? initialBizDate;
  final LocalTransaction? editingTransaction;

  @override
  State<RecordTransactionScreen> createState() =>
      _RecordTransactionScreenState();
}

class _RecordTransactionScreenState extends State<RecordTransactionScreen> {
  final CalculatorEngine _engine = CalculatorEngine();
  late final TextEditingController _noteCtrl;

  late String _txType; // 'expense' | 'income' | 'transfer'
  String? _selectedLedgerId;
  String? _selectedAccountId;
  String? _selectedToAccountId;
  String? _selectedRootCategoryId;
  String? _selectedCategoryId;
  String? _selectedSavingPlanId;
  late String _bizDate;
  String? _bizTime;
  String? _feedback;
  bool _isError = false;
  bool _saving = false;

  bool get _isEditing => widget.editingTransaction != null;

  /// Investment accounts never accept expense/income/refund transactions; they
  /// only participate in personal transfers (buy/sell) per `docs/design.md` §5.3.
  List<LocalAccount> get _activeAccounts => widget.controller.accounts
      .where(
        (a) =>
            a.archivedAt == null &&
            a.deletedAt == null &&
            (_txType == 'transfer' ||
                a.accountGroup != AccountCatalog.groupInvestment),
      )
      .toList(growable: false);

  ({
    List<LocalAccount> ownAccounts,
    List<LocalLedgerBoundAccount> memberAccounts,
  })
  _selectableAccounts({required bool isDestination}) {
    final lid = _selectedLedgerId;
    if (lid == null) {
      // Unlinked personal transfer: all own active personal accounts on both ends
      return (ownAccounts: _activeAccounts, memberAccounts: const []);
    }
    final allowMember =
        ((_txType == 'income' || _txType == 'refund') && !isDestination) ||
        (_txType == 'transfer' && isDestination);
    return widget.controller.selectableAccountsForLedger(
      lid,
      allowMemberInflow: allowMember,
    );
  }

  List<LocalCategory> get _ledgerCategories => widget.controller.allCategories
      .where(
        (c) =>
            c.ledgerId == _selectedLedgerId &&
            c.kind == _txType &&
            c.archivedAt == null &&
            c.deletedAt == null,
      )
      .toList(growable: false);

  List<LocalSavingPlan> get _activePlans {
    final allowedOwnIds = _selectedLedgerId == null
        ? _activeAccounts.map((a) => a.id).toSet()
        : widget.controller
              .selectableAccountsForLedger(_selectedLedgerId!)
              .ownAccounts
              .map((a) => a.id)
              .toSet();
    return widget.controller.savingPlans
        .where(
          (p) =>
              p.status == 'active' &&
              p.deletedAt == null &&
              p.accountId != null &&
              allowedOwnIds.contains(p.accountId),
        )
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    final edit = widget.editingTransaction;
    _txType = edit?.type ?? widget.initialType;
    // Preserve exact historical ledgerId when editing (even when null on unlinked transfers!)
    String? initialLedger = edit != null
        ? edit.ledgerId
        : (widget.initialLedgerId ?? widget.controller.selectedLedger?.id);
    if (edit == null &&
        _txType == 'transfer' &&
        widget.initialLedgerId == null &&
        widget.initialSavingPlanId != null &&
        widget.initialToAccountId != null &&
        initialLedger != null) {
      final ledgerOwnIds = widget.controller
          .selectableAccountsForLedger(initialLedger)
          .ownAccounts
          .map((a) => a.id)
          .toSet();
      if (!ledgerOwnIds.contains(widget.initialToAccountId)) {
        // Plan target account is not bound to the selected ledger; default to
        // personal unlinked transfer so depositing preserves the plan account.
        initialLedger = null;
      }
    }
    _selectedLedgerId = initialLedger;
    _selectedSavingPlanId = edit?.savingPlanId ?? widget.initialSavingPlanId;
    _bizDate =
        edit?.bizDate ??
        widget.initialBizDate ??
        widget.controller.todayBizDate;
    // Preserve exact null bizTime in edit mode (§4.2); only default to Shanghai clock for new records
    _bizTime = edit != null ? edit.bizTime : CashewClock.nowBizTime();
    _noteCtrl = TextEditingController(
      text: edit?.note ?? widget.initialNote ?? '',
    );

    if (edit != null) {
      final initialAmt = CashewMoneyFormat.formatCents(
        edit.amountCent,
        includeCurrencySymbol: false,
        useGrouping: false,
      );
      for (final ch in initialAmt.split('')) {
        _engine.pressKey(ch);
      }
      _selectedAccountId = edit.accountId;
      _selectedToAccountId = edit.toAccountId;
      _selectedCategoryId = edit.categoryId;
      if (edit.categoryId != null) {
        final match = widget.controller.allCategories
            .where((c) => c.id == edit.categoryId)
            .firstOrNull;
        _selectedRootCategoryId = match?.parentId ?? edit.categoryId;
      }
    } else {
      if (widget.initialAmountCent != null && widget.initialAmountCent! > 0) {
        _engine.setFromCents(widget.initialAmountCent!);
      }
      _selectedAccountId = widget.initialAccountId;
      _selectedToAccountId = widget.initialToAccountId;
      if (widget.initialCategoryId != null && _txType != 'transfer') {
        _selectedCategoryId = widget.initialCategoryId;
      }
      _syncDefaults();
    }
  }

  void _syncDefaults() {
    // Never silently replace archived historical account/category while editing!
    if (_isEditing) return;
    final srcSel = _selectableAccounts(isDestination: false);
    final dstSel = _selectableAccounts(isDestination: true);
    final srcIds = <String>{
      for (final a in srcSel.ownAccounts) a.id,
      for (final b in srcSel.memberAccounts) b.accountId,
    };
    final dstIds = <String>{
      for (final a in dstSel.ownAccounts) a.id,
      for (final b in dstSel.memberAccounts) b.accountId,
    };

    if (_selectedAccountId == null || !srcIds.contains(_selectedAccountId)) {
      if (srcSel.ownAccounts.isNotEmpty) {
        _selectedAccountId = _txType == 'transfer'
            ? srcSel.ownAccounts
                  .firstWhere(
                    (a) => a.id != _selectedToAccountId,
                    orElse: () => srcSel.ownAccounts.first,
                  )
                  .id
            : srcSel.ownAccounts.first.id;
      } else if (srcSel.memberAccounts.isNotEmpty) {
        _selectedAccountId = srcSel.memberAccounts.first.accountId;
      } else {
        _selectedAccountId = null;
      }
    }

    if (_txType == 'transfer') {
      if (_selectedToAccountId == null ||
          !dstIds.contains(_selectedToAccountId)) {
        final otherOwn = dstSel.ownAccounts
            .where((a) => a.id != _selectedAccountId)
            .firstOrNull;
        if (otherOwn != null) {
          _selectedToAccountId = otherOwn.id;
        } else if (dstSel.memberAccounts.isNotEmpty) {
          _selectedToAccountId = dstSel.memberAccounts.first.accountId;
        } else {
          _selectedToAccountId = dstSel.ownAccounts.firstOrNull?.id;
        }
      }
    }

    if (_txType != 'transfer') {
      final cats = _ledgerCategories;
      final roots = cats.where((c) => c.parentId == null).toList();
      if (roots.isNotEmpty) {
        if (_selectedCategoryId != null &&
            cats.any((c) => c.id == _selectedCategoryId)) {
          final current = cats.firstWhere((c) => c.id == _selectedCategoryId);
          _selectedRootCategoryId = current.parentId ?? current.id;
        } else {
          _selectedRootCategoryId = roots.first.id;
          _selectedCategoryId = roots.first.id;
        }
      } else {
        _selectedRootCategoryId = null;
        _selectedCategoryId = null;
      }
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _onKey(String key) {
    setState(() {
      _feedback = null;
      _isError = false;
      _engine.pressKey(key);
    });
  }

  void _swapTransferAccounts() {
    setState(() {
      final tmp = _selectedAccountId;
      _selectedAccountId = _selectedToAccountId;
      _selectedToAccountId = tmp;
    });
  }

  Future<void> _openCategoryManage() async {
    final ledgerId = _selectedLedgerId ?? widget.controller.selectedLedger?.id;
    if (ledgerId == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CashewCategoryManageScreen(
          controller: widget.controller,
          ledgerId: ledgerId,
        ),
      ),
    );
    if (mounted) {
      setState(() => _syncDefaults());
    }
  }

  Future<void> _pickAccount({required bool isDestination}) async {
    final lid = _selectedLedgerId;
    final sel = _selectableAccounts(isDestination: isDestination);
    final picked = await RecordAccountPickerSheet.show(
      context,
      controller: widget.controller,
      accounts: sel.ownAccounts,
      memberAccounts: sel.memberAccounts,
      title: isDestination
          ? '选择转入账户'
          : (_txType == 'transfer' ? '选择转出账户' : '选择账户'),
      initialAccountId: isDestination
          ? _selectedToAccountId
          : _selectedAccountId,
      emptyMessage: lid == null
          ? '暂无可用账户，请先在资产页添加账户'
          : '当前账本暂无绑定账户，请先前往账本详情绑定账户',
      emptyActionLabel: '前往绑定账户',
      onEmptyAction: lid == null
          ? null
          : () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LedgerBoundAccountsScreen(
                    controller: widget.controller,
                    ledgerId: lid,
                  ),
                ),
              );
              if (mounted) {
                setState(_syncDefaults);
              }
            },
    );
    if (picked != null && mounted) {
      setState(() {
        if (isDestination) {
          _selectedToAccountId = picked;
          if (!widget.controller.isOwnAccount(picked)) {
            _selectedSavingPlanId = null;
          }
        } else {
          _selectedAccountId = picked;
          if (!widget.controller.isOwnAccount(picked)) {
            _selectedSavingPlanId = null;
          }
        }
      });
    }
  }

  Future<void> _pickLedger() async {
    final picked = await RecordLedgerPickerSheet.show(
      context,
      controller: widget.controller,
      allowUnlinked: _txType == 'transfer',
      initialLedgerId: _selectedLedgerId,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedLedgerId = picked.ledgerId;
        if (_selectedSavingPlanId != null &&
            !_activePlans.any((p) => p.id == _selectedSavingPlanId)) {
          _selectedSavingPlanId = null;
        }
        _syncDefaults();
      });
    }
  }

  Future<void> _pickSavingPlan() async {
    final plans = _activePlans;
    final picked = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        return CashewBottomSheetShell(
          title: '关联存钱计划',
          onClose: () => Navigator.of(ctx).pop(_selectedSavingPlanId),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '不关联计划',
                  style: CashewTypography.billTitle(color: colors.ink2),
                ),
                trailing: _selectedSavingPlanId == null
                    ? Icon(Icons.check_rounded, color: colors.brandText)
                    : null,
                onTap: () => Navigator.of(ctx).pop(''),
              ),
              for (final p in plans)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    p.name,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  subtitle: Text(
                    '目标 ${CashewMoneyFormat.formatCents(p.targetAmountCent)}',
                    style: CashewTypography.caption(color: colors.ink3),
                  ),
                  trailing: p.id == _selectedSavingPlanId
                      ? Icon(Icons.check_rounded, color: colors.brandText)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(p.id),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedSavingPlanId = picked.isEmpty ? null : picked;
        if (_selectedSavingPlanId != null) {
          final plan = plans
              .where((p) => p.id == _selectedSavingPlanId)
              .firstOrNull;
          if (plan?.accountId != null) {
            if (_txType == 'transfer') {
              _selectedToAccountId = plan!.accountId;
            } else if (_txType == 'income') {
              _selectedAccountId = plan!.accountId;
            }
          }
        }
      });
    }
  }

  Future<void> _pickDateTime() async {
    final picked = await RecordDateTimePickerSheet.show(
      context,
      initialBizDate: _bizDate,
      initialBizTime: _bizTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _bizDate = picked.bizDate;
      _bizTime = picked.bizTime;
    });
  }

  String _timePillLabel() {
    final today = widget.controller.todayBizDate;
    final suffix = _bizTime != null ? ' $_bizTime' : '';
    if (_bizDate == today) return '今天$suffix';
    return '${_bizDate.substring(5)}$suffix';
  }

  Future<void> _onSave({required bool closeOnSuccess}) async {
    if (_saving) return;
    if (_engine.hasPendingExpression) {
      final eval = _engine.evaluateInPlace();
      setState(() {
        _isError = !eval.isValid;
        _feedback = eval.isValid ? null : _errorText(eval.error);
      });
      return;
    }

    final eval = _engine.evaluateForSave();
    if (!eval.isValid || eval.amountCent == null) {
      setState(() {
        _isError = true;
        _feedback = _errorText(eval.error);
      });
      return;
    }

    if (_selectedAccountId == null) {
      setState(() {
        _isError = true;
        _feedback = '请先在资产页添加至少一个个人账户';
      });
      return;
    }

    setState(() {
      _saving = true;
      _feedback = null;
      _isError = false;
    });

    try {
      if (_isEditing) {
        final edit = widget.editingTransaction!;
        await widget.controller.updateTransactionOffline(
          transactionId: edit.id,
          amountCent: eval.amountCent!,
          accountId: _selectedAccountId!,
          toAccountId: edit.type == 'transfer' ? _selectedToAccountId : null,
          categoryId: (edit.type == 'expense' || edit.type == 'income')
              ? _selectedCategoryId
              : null,
          originalTransactionId: edit.originalTransactionId,
          ledgerId: _selectedLedgerId,
          clearLedgerId:
              edit.type == 'transfer' &&
              _selectedLedgerId == null &&
              edit.ledgerId != null,
          savingPlanId: (edit.type == 'transfer' || edit.type == 'income')
              ? _selectedSavingPlanId
              : null,
          clearSavingPlanId:
              (edit.type == 'transfer' || edit.type == 'income') &&
              _selectedSavingPlanId == null &&
              edit.savingPlanId != null,
          bizDate: _bizDate,
          bizTime: _bizTime,
          note: _noteCtrl.text,
        );
      } else if (_txType == 'transfer') {
        if (_selectedToAccountId == null) {
          throw const TransactionStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '请选择转入账户',
          );
        }
        // Investment accounts can never bind a ledger, so any transfer touching
        // one stays a pure personal transfer without a linked ledger.
        final involvesInvestment =
            widget.controller.accounts.any(
              (a) =>
                  (a.id == _selectedAccountId ||
                      a.id == _selectedToAccountId) &&
                  a.accountGroup == AccountCatalog.groupInvestment,
            );
        final effectiveLedgerId = involvesInvestment ? null : _selectedLedgerId;
        if (effectiveLedgerId != null &&
            !widget.controller.isOwnAccount(_selectedToAccountId!)) {
          await widget.controller.createLedgerTransferOffline(
            ledgerId: effectiveLedgerId,
            amountCent: eval.amountCent!,
            fromAccountId: _selectedAccountId!,
            toAccountId: _selectedToAccountId!,
            bizDate: _bizDate,
            bizTime: _bizTime,
            note: _noteCtrl.text,
          );
        } else {
          await widget.controller.createPersonalTransferOffline(
            amountCent: eval.amountCent!,
            fromAccountId: _selectedAccountId!,
            toAccountId: _selectedToAccountId!,
            ledgerId: effectiveLedgerId,
            savingPlanId: _selectedSavingPlanId,
            bizDate: _bizDate,
            bizTime: _bizTime,
            note: _noteCtrl.text,
          );
        }
      } else {
        if (_selectedCategoryId == null) {
          throw const TransactionStorageException(
            errorCode: 'VALIDATION_FAILED',
            message: '请选择分类',
          );
        }
        await widget.controller.createLedgerTransactionOffline(
          type: _txType,
          amountCent: eval.amountCent!,
          accountId: _selectedAccountId!,
          categoryId: _selectedCategoryId!,
          ledgerId: _selectedLedgerId,
          savingPlanId: _txType == 'income' ? _selectedSavingPlanId : null,
          bizDate: _bizDate,
          bizTime: _bizTime,
          note: _noteCtrl.text,
        );
      }

      if (!mounted) return;
      if (closeOnSuccess) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _engine.clear();
          _noteCtrl.clear();
          _isError = false;
          _feedback = '已保存：${CashewMoneyFormat.formatCents(eval.amountCent!)}';
        });
      }
    } on TransactionStorageException catch (e) {
      if (mounted && e.errorCode == 'OPENING_EFFECTIVE_DATE_VIOLATION') {
        final savedAtomically = await _promptOpeningDateShiftAndSaveAtomically(
          amountCent: eval.amountCent!,
          accountId: _selectedAccountId!,
          toAccountId: _txType == 'transfer' ? _selectedToAccountId : null,
        );
        if (savedAtomically && mounted) {
          if (closeOnSuccess) {
            Navigator.of(context).pop(true);
          } else {
            setState(() {
              _engine.clear();
              _noteCtrl.clear();
              _isError = false;
              _feedback =
                  '已前移期初并保存：${CashewMoneyFormat.formatCents(eval.amountCent!)}';
            });
          }
          return;
        }
      }
      if (mounted) {
        setState(() {
          _isError = true;
          _feedback = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _promptOpeningDateShiftAndSaveAtomically({
    required int amountCent,
    required String accountId,
    String? toAccountId,
  }) async {
    final ctrl = widget.controller;
    final affectedAccs = [
      for (final a in ctrl.accounts)
        if ((a.id == accountId || a.id == toAccountId) &&
            a.openingEffectiveDate != null &&
            _bizDate.compareTo(a.openingEffectiveDate!) < 0)
          a,
    ];
    if (affectedAccs.isEmpty) return false;

    final edit = widget.editingTransaction;
    final editingId = edit?.id;
    // Include ALL existing active transactions (INCLUDING the original version of editingId)
    // so balanceBeforeShift reflects the true pre-edit balance, while replacingTransactionId
    // swaps it for the new version when computing balanceIfKeepOpening & suggestedOpening!
    final existingTxInputs = ctrl.allTransactions
        .where(
          (t) => t.deletedAt == null && !t.authorDetached && !t.accountMasked,
        )
        .map(
          (t) => BalanceTransactionInput(
            id: t.id,
            type: t.type,
            amountCent: t.amountCent,
            accountId: t.accountId,
            toAccountId: t.toAccountId,
            bizDate: t.bizDate,
          ),
        )
        .toList(growable: false);
    final existingAdjInputs = ctrl.accountAdjustments
        .where((a) => a.deletedAt == null)
        .map(
          (a) => BalanceAdjustmentInput(
            id: a.id,
            accountId: a.accountId,
            deltaCent: a.deltaCent,
            effectiveDate: a.effectiveDate,
          ),
        )
        .toList(growable: false);

    final effectiveType = edit?.type ?? _txType;
    final pendingTxInput = BalanceTransactionInput(
      id: editingId ?? 'pending_backfill',
      type: effectiveType,
      amountCent: amountCent,
      accountId: accountId,
      toAccountId: effectiveType == 'transfer' ? toAccountId : null,
      bizDate: _bizDate,
    );

    final previews =
        <({LocalAccount account, OpeningDateShiftPreview preview})>[
          for (final acc in affectedAccs)
            (
              account: acc,
              preview: AccountBalanceEngine.buildOpeningDateShiftPreview(
                account: BalanceAccountInput(
                  id: acc.id,
                  accountGroup: acc.accountGroup,
                  includeInNetWorth: acc.includeInNetWorth,
                  openingBalanceCent: acc.openingBalanceCent,
                  openingEffectiveDate: acc.openingEffectiveDate,
                ),
                existingTransactions: existingTxInputs,
                existingAdjustments: existingAdjInputs,
                backfillTransactions: [pendingTxInput],
                proposedOpeningEffectiveDate: _bizDate,
                asOfDate: ctrl.todayBizDate,
                replacingTransactionId: editingId,
              ),
            ),
        ];

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        return AlertDialog(
          backgroundColor: colors.surfaceCard,
          title: const Text('补录早于期初生效日'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < previews.length; i++) ...[
                  if (i > 0) Divider(height: 18, color: colors.divider),
                  Text(
                    '账户「${previews[i].account.name}」期初生效日为 ${previews[i].account.openingEffectiveDate}，'
                    '当前日期为 $_bizDate。',
                    style: CashewTypography.caption(color: colors.ink2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '当前余额：${CashewMoneyFormat.formatCents(previews[i].preview.balanceBeforeShiftCent)}',
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  Text(
                    '仅前移生效日后余额：${CashewMoneyFormat.formatCents(previews[i].preview.balanceIfKeepOpeningCent)}',
                    style: CashewTypography.caption(color: colors.ink2),
                  ),
                  Text(
                    '前移并自动反推期初（保持当前余额不变）：建议期初 ${CashewMoneyFormat.formatCents(previews[i].preview.suggestedOpeningBalanceCent)}',
                    style: CashewTypography.caption(color: colors.brandText),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('keep'),
              child: const Text('仅前移生效日'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('adjust'),
              child: const Text('前移并调整期初'),
            ),
          ],
        );
      },
    );
    if (choice == null) return false;

    final shifts = [
      for (final item in previews)
        AccountOpeningShiftMutation(
          account: item.account,
          newOpeningBalanceCent: choice == 'adjust'
              ? item.preview.suggestedOpeningBalanceCent
              : item.account.openingBalanceCent,
          newOpeningEffectiveDate: _bizDate,
        ),
    ];

    await ctrl.shiftOpeningDatesAndSaveTransaction(
      accountShifts: shifts,
      editingTransactionId: edit?.id,
      type: effectiveType,
      amountCent: amountCent,
      accountId: accountId,
      toAccountId: effectiveType == 'transfer' ? toAccountId : null,
      categoryId: (effectiveType == 'expense' || effectiveType == 'income')
          ? _selectedCategoryId
          : null,
      originalTransactionId: edit?.originalTransactionId,
      ledgerId: _selectedLedgerId,
      clearLedgerId:
          edit != null &&
          edit.type == 'transfer' &&
          _selectedLedgerId == null &&
          edit.ledgerId != null,
      savingPlanId: (effectiveType == 'transfer' || effectiveType == 'income')
          ? _selectedSavingPlanId
          : null,
      clearSavingPlanId:
          edit != null &&
          (edit.type == 'transfer' || edit.type == 'income') &&
          _selectedSavingPlanId == null &&
          edit.savingPlanId != null,
      bizDate: _bizDate,
      bizTime: _bizTime,
      note: _noteCtrl.text,
    );
    return true;
  }

  String _errorText(CalculatorError? error) => switch (error) {
    CalculatorError.amountOverflow => '单笔金额不可超过 ¥999,999,999.99',
    CalculatorError.amountMustBePositive => '请输入大于 ¥0.00 的金额',
    CalculatorError.invalidExpression || null => '表达式格式有误',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    // Index ALL accounts (including archived) so editing a historical bill on an archived account displays its real name
    final accountById = {for (final a in ctrl.accounts) a.id: a};
    final ledgerById = {for (final l in ctrl.ledgers) l.id: l};
    final planById = {for (final p in ctrl.savingPlans) p.id: p};

    final selectedAcc = _selectedAccountId != null
        ? accountById[_selectedAccountId!]
        : null;
    final selectedToAcc = _selectedToAccountId != null
        ? accountById[_selectedToAccountId!]
        : null;
    final selectedLedger = _selectedLedgerId != null
        ? ledgerById[_selectedLedgerId!]
        : null;
    final selectedPlan = _selectedSavingPlanId != null
        ? planById[_selectedSavingPlanId!]
        : null;

    final amountColor = switch (_txType) {
      'expense' => colors.expense,
      'income' => colors.income,
      'refund' => colors.refund,
      'transfer' => colors.brandText,
      _ => colors.ink,
    };
    final ledgerLocked =
        _isEditing && widget.editingTransaction!.scope == 'ledger';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.canvasRecordStart, colors.canvasRecordEnd],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Top bar: X | [支出 | 收入 | 转账] | (+)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    CashewHeaderIconButton(
                      key: const Key('record_close_btn'),
                      icon: Icons.close_rounded,
                      iconSize: 23,
                      tooltip: '关闭',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    Container(
                      height: 42,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: colors.segmentedTrack,
                        borderRadius: BorderRadius.circular(CashewRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_txType == 'refund')
                            _TypeSegmentTab(
                              key: const Key('record_type_refund'),
                              label: '退款',
                              selected: true,
                              activeColor: colors.refund,
                              onTap: null,
                            )
                          else
                            for (final entry in const [
                              ('expense', '支出'),
                              ('income', '收入'),
                              ('transfer', '转账'),
                            ])
                              _TypeSegmentTab(
                                key: Key('record_type_${entry.$1}'),
                                label: entry.$2,
                                selected: _txType == entry.$1,
                                activeColor: entry.$1 == 'expense'
                                    ? colors.expense
                                    : (entry.$1 == 'income'
                                          ? colors.income
                                          : colors.ink),
                                onTap: _isEditing
                                    ? null
                                    : () {
                                        setState(() {
                                          _txType = entry.$1;
                                          _feedback = null;
                                          if (_txType == 'expense') {
                                            _selectedSavingPlanId = null;
                                          }
                                          _syncDefaults();
                                        });
                                      },
                              ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (_txType != 'transfer' && _txType != 'refund')
                      CashewHeaderIconButton(
                        key: const Key('record_manage_categories_btn'),
                        icon: Icons.add_circle_outline_rounded,
                        iconSize: 23,
                        tooltip: '分类管理',
                        onTap: _openCategoryManage,
                      )
                    else
                      const SizedBox(width: 42, height: 42),
                  ],
                ),
              ),

              // Main body: Category Grid (expense/income), Refund Summary, OR Dual Account Cards (transfer)
              Expanded(
                child: _txType == 'transfer'
                    ? _buildTransferBody(
                        context,
                        fromAccount: selectedAcc,
                        toAccount: selectedToAcc,
                      )
                    : (_txType == 'refund'
                          ? _buildRefundEditBody(context)
                          : _buildCategoryGridBody(context)),
              ),

              // Bottom docked keypad area (`QianjiKeypadDock`)
              Container(
                decoration: BoxDecoration(
                  color: colors.keypadDock,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(CashewRadius.keypadDockTop),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Pill row `3:415`: left-aligned at x=14, 8px gaps.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              if (_txType != 'transfer') ...[
                                _MetaPill(
                                  key: const Key('record_account_pill'),
                                  label:
                                      ctrl.displayAccountName(
                                        _selectedAccountId,
                                        ledgerId: _selectedLedgerId,
                                      ) ??
                                      '选择账户',
                                  onTap: () =>
                                      _pickAccount(isDestination: false),
                                ),
                                const SizedBox(width: 8),
                              ],
                              _MetaPill(
                                key: const Key('record_ledger_pill'),
                                label: selectedLedger?.name ?? '不挂靠账本',
                                onTap: ledgerLocked ? null : _pickLedger,
                              ),
                              const SizedBox(width: 8),
                              _MetaPill(
                                key: const Key('record_time_pill'),
                                label: _timePillLabel(),
                                onTap: _pickDateTime,
                              ),
                              if ((_txType == 'income' ||
                                      _txType == 'transfer') &&
                                  (_activePlans.isNotEmpty ||
                                      _selectedSavingPlanId != null)) ...[
                                const SizedBox(width: 8),
                                _MetaPill(
                                  key: const Key('record_saving_plan_pill'),
                                  label: selectedPlan != null
                                      ? '计划:${selectedPlan.name}'
                                      : '+ 存钱计划',
                                  highlight: selectedPlan != null,
                                  onTap: _pickSavingPlan,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // White Note + Amount Bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('record_note_input'),
                                controller: _noteCtrl,
                                style: CashewTypography.body(color: colors.ink),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: '点此输入备注...',
                                  hintStyle: CashewTypography.body(
                                    color: colors.inputPlaceholderOnWhite,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 1,
                              height: 22,
                              color: colors.divider,
                            ),
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 145),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  _engine.displayText,
                                  key: const Key('keypad_display_amount'),
                                  style: CashewTypography.recordAmount(
                                    color: amountColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'CNY',
                              style: CashewTypography.captionMedium(
                                color: colors.ink3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_feedback != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _feedback!,
                            key: const Key('record_feedback_text'),
                            style: CashewTypography.captionMedium(
                              color: _isError ? colors.expense : colors.income,
                            ),
                          ),
                        ),
                      ),

                    if (MediaQuery.viewInsetsOf(context).bottom <= 80)
                      CashewQianjiKeypad(
                        docked: true,
                        hasPendingExpression: _engine.hasPendingExpression,
                        secondaryLabel: _isEditing ? '清零' : '再记',
                        onSecondaryTap: _isEditing
                            ? () => setState(() {
                                _engine.clear();
                                _feedback = null;
                                _isError = false;
                              })
                            : null,
                        onKeyTap: _onKey,
                        onSave: () => _onSave(closeOnSuccess: true),
                        onSaveAndContinue: _isEditing
                            ? null
                            : () => _onSave(closeOnSuccess: false),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            CashewSecondaryButton(
                              key: const Key('record_hide_keyboard_btn'),
                              label: '完成备注',
                              minHeight: 36,
                              onPressed: () => FocusScope.of(context).unfocus(),
                            ),
                            const SizedBox(width: 8),
                            CashewPrimaryButton(
                              key: const Key('record_keyboard_save_btn'),
                              label: '保存',
                              minHeight: 36,
                              borderRadius: 10,
                              onPressed: () => _onSave(closeOnSuccess: true),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRefundEditBody(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    final edit = widget.editingTransaction;
    final origId = edit?.originalTransactionId;
    final origTx = origId == null
        ? null
        : ctrl.allTransactions.where((t) => t.id == origId).firstOrNull;
    final origCat = origTx?.categoryId != null
        ? ctrl.allCategories
              .where((c) => c.id == origTx!.categoryId)
              .firstOrNull
        : null;
    final origCatName =
        origCat?.name ?? origTx?.detachedCategoryName ?? '原支出';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Container(
        key: const Key('record_refund_origin_card'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: colors.shadowAmbient,
              offset: const Offset(0, 6),
              blurRadius: 16,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.undo_rounded,
                    size: 20,
                    color: colors.refund,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '编辑退款 · $origCatName',
                        style: CashewTypography.drawerTitle(color: colors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        origTx != null
                            ? '原支出 ${origTx.bizDate} · ${CashewMoneyFormat.formatCents(origTx.amountCent)}'
                            : '已关联原支出流水（类型与归属账本不可更改）',
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (origTx?.note?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Text(
                '原备注：${origTx!.note!.trim()}',
                style: CashewTypography.caption(color: colors.ink2),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryGridBody(BuildContext context) {
    final colors = context.cashewColors;
    final allCats = _ledgerCategories;
    final roots = allCats.where((c) => c.parentId == null).toList();
    final childrenByParent = <String, List<LocalCategory>>{};
    for (final c in allCats) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    if (roots.isEmpty) {
      return Center(
        child: Text(
          '当前账本暂无分类，点击右上角「+」管理分类',
          style: CashewTypography.body(color: colors.ink3),
        ),
      );
    }

    final rows = <List<LocalCategory>>[];
    for (var i = 0; i < roots.length; i += 5) {
      rows.add(roots.sublist(i, (i + 5) > roots.length ? roots.length : i + 5));
    }

    final activeColor = _txType == 'income' ? colors.income : colors.expense;
    final activeTextColor = _txType == 'income'
        ? colors.income
        : colors.expense;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      children: [
        for (final row in rows) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: i < row.length
                      ? _CategoryRootTile(
                          category: row[i],
                          selected: _selectedRootCategoryId == row[i].id,
                          hasChildren:
                              (childrenByParent[row[i].id]?.isNotEmpty ??
                              false),
                          activeColor: activeColor,
                          activeTextColor: activeTextColor,
                          onTap: () {
                            setState(() {
                              _selectedRootCategoryId = row[i].id;
                              // Direct record on root is allowed per §5.2
                              _selectedCategoryId = row[i].id;
                            });
                          },
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
          // Inline Sub-category Bubble (`3:275` exact design!)
          if (row.any(
            (r) =>
                r.id == _selectedRootCategoryId &&
                (childrenByParent[r.id]?.isNotEmpty ?? false),
          )) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('record_subcategory_bubble'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              decoration: BoxDecoration(
                color: colors.segmentedTrack.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(CashewRadius.subBubble),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  for (final sub in childrenByParent[_selectedRootCategoryId!]!)
                    SizedBox(
                      width: 62,
                      child: InkWell(
                        key: Key('record_subcat_${sub.id}'),
                        onTap: () =>
                            setState(() => _selectedCategoryId = sub.id),
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CashewCategoryIcon(
                              icon: sub.icon,
                              name: sub.name,
                              diameter: 42,
                              size: 24,
                              background: _selectedCategoryId == sub.id
                                  ? activeColor
                                  : colors.surfaceCard,
                              color: _selectedCategoryId == sub.id
                                  ? Colors.white
                                  : colors.ink2,
                              border:
                                  _selectedCategoryId == sub.id &&
                                      CategoryIconCatalog.isCustomImageIcon(
                                        sub.icon,
                                      )
                                  ? Border.all(color: activeColor, width: 2)
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              sub.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CashewTypography.caption(
                                color: _selectedCategoryId == sub.id
                                    ? activeTextColor
                                    : colors.ink2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildTransferBody(
    BuildContext context, {
    required LocalAccount? fromAccount,
    required LocalAccount? toAccount,
  }) {
    final colors = context.cashewColors;
    final overview = widget.controller.netWorthOverview;
    final fromBal = fromAccount != null
        ? (overview.balanceCentByAccountId[fromAccount.id] ??
              fromAccount.openingBalanceCent)
        : 0;
    final toMember = toAccount == null && _selectedToAccountId != null
        ? widget.controller.findBoundAccount(
            _selectedToAccountId!,
            ledgerId: _selectedLedgerId,
          )
        : null;
    final toBal = toAccount != null
        ? (overview.balanceCentByAccountId[toAccount.id] ??
              toAccount.openingBalanceCent)
        : (toMember?.currentBalanceCent ?? 0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: Column(
        children: [
          _TransferAccountCard(
            key: const Key('transfer_from_account_card'),
            account: fromAccount,
            placeholder: '选择转出账户',
            balanceCent: fromBal,
            onTap: () => _pickAccount(isDestination: false),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const Key('transfer_swap_button'),
            onTap: toMember == null ? _swapTransferAccounts : null,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: colors.shadowAmbient,
                    offset: const Offset(0, 4),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Icon(
                Icons.swap_vert_rounded,
                size: 24,
                color: toMember == null ? colors.brandText : colors.ink3,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _TransferAccountCard(
            key: const Key('transfer_to_account_card'),
            account: toAccount,
            memberAccount: toMember,
            placeholder: '选择转入账户',
            balanceCent: toBal,
            onTap: () => _pickAccount(isDestination: true),
          ),
        ],
      ),
    );
  }
}

class _TypeSegmentTab extends StatelessWidget {
  const _TypeSegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.activeColor,
    this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? colors.surfaceCard : Colors.transparent,
          borderRadius: BorderRadius.circular(CashewRadius.pill),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.shadowAmbient,
                    offset: const Offset(0, 2),
                    blurRadius: 6,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: CashewTypography.cjk(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? activeColor : colors.ink2,
          ),
        ),
      ),
    );
  }
}

class _CategoryRootTile extends StatelessWidget {
  const _CategoryRootTile({
    required this.category,
    required this.selected,
    required this.hasChildren,
    required this.activeColor,
    required this.activeTextColor,
    required this.onTap,
  });

  final LocalCategory category;
  final bool selected;
  final bool hasChildren;
  final Color activeColor;
  final Color activeTextColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      key: Key('record_cat_${category.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CashewCategoryIcon(
                icon: category.icon,
                name: category.name,
                diameter: 48,
                size: 26,
                background: selected ? activeColor : colors.segmentedTrack,
                color: selected ? Colors.white : colors.ink2,
                border:
                    selected &&
                        CategoryIconCatalog.isCustomImageIcon(category.icon)
                    ? Border.all(color: activeColor, width: 2)
                    : null,
              ),
              if (hasChildren)
                Positioned(
                  right: -2,
                  bottom: -1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? activeColor : colors.ink3,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.canvas, width: 1.5),
                    ),
                    child: const Text(
                      '•••',
                      style: TextStyle(
                        fontSize: 6,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            category.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CashewTypography.caption(
              color: selected ? activeTextColor : colors.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _TransferAccountCard extends StatelessWidget {
  const _TransferAccountCard({
    super.key,
    required this.account,
    this.memberAccount,
    required this.placeholder,
    required this.balanceCent,
    required this.onTap,
  });

  final LocalAccount? account;
  final LocalLedgerBoundAccount? memberAccount;
  final String placeholder;
  final int balanceCent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final hasAny = account != null || memberAccount != null;
    final iconKey = account?.iconKey ?? memberAccount?.iconKey;
    final subType = account?.subType ?? memberAccount?.subType;
    final displayTitle = account != null
        ? account!.name
        : memberAccount != null
        ? '${memberAccount!.ownerNickname}·${memberAccount!.name}'
        : placeholder;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: colors.shadowAmbient,
              offset: const Offset(0, 6),
              blurRadius: 16,
            ),
          ],
        ),
        child: Row(
          children: [
            if (hasAny && iconKey != null && subType != null)
              CashewAccountIcon(iconKey: iconKey, subType: subType, size: 38)
            else
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  color: colors.ink3,
                  size: 18,
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.drawerTitle(color: colors.ink),
              ),
            ),
            if (hasAny)
              Text(
                CashewMoneyFormat.formatCents(balanceCent),
                style: CashewTypography.billAmount(color: colors.ink),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    super.key,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CashewRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: highlight ? colors.brandSoftBg : colors.surfaceCard,
          borderRadius: BorderRadius.circular(CashewRadius.pill),
        ),
        child: Text(
          label,
          // Figma `3:417`: PingFang SC 12.5 / Medium.
          style: CashewTypography.cjk(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            height: 18 / 12.5,
            color: highlight
                ? colors.brandText
                : (onTap == null ? colors.ink3 : colors.ink),
          ),
        ),
      ),
    );
  }
}
