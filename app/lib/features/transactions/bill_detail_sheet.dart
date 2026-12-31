import 'package:material_ui/material_ui.dart';

import '../../core/domain/calculator_engine.dart';
import '../../core/domain/cashew_clock.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../accounts/asset_detail_screen.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/ledger_bound_accounts_screen.dart';
import '../search/bill_search_screen.dart';
import 'record_datetime_picker_sheet.dart';
import 'record_picker_sheets.dart';
import 'record_transaction_screen.dart';

/// 1:1 Figma restoration of `09 账单详情 · 底部抽屉` (`10:2162`) per `docs/design.md` §3.2 & §5.4.
///
/// Source label strictly follows `docs/design.md` §5.4 (`手动记账 / 周期记账 / CSV导入`).
class BillDetailSheet extends StatefulWidget {
  const BillDetailSheet({
    super.key,
    required this.controller,
    required this.transaction,
  });

  final CashewAppController controller;
  final LocalTransaction transaction;

  static Future<void> show(
    BuildContext context, {
    required CashewAppController controller,
    required LocalTransaction transaction,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) =>
          BillDetailSheet(controller: controller, transaction: transaction),
    );
  }

  static ({
    bool canRefund,
    bool canCopy,
    bool canEdit,
    bool canDelete,
    int remainingRefundableCent,
  })
  computeActions(CashewAppController ctrl, LocalTransaction tx) {
    final currentUserId = ctrl.activeSession?.userId;
    final isCreator = currentUserId != null && tx.createdBy == currentUserId;
    final isFrozen = tx.authorDetached;
    final isPersonalArchive =
        tx.scope == 'user' && tx.originTransactionId != null;
    final isTargetAccountOwner =
        !isCreator &&
        tx.scope == 'ledger' &&
        (((tx.type == 'income' || tx.type == 'refund') &&
                tx.accountId != null &&
                ctrl.isOwnAccount(tx.accountId!)) ||
            (tx.type == 'transfer' &&
                tx.toAccountId != null &&
                ctrl.isOwnAccount(tx.toAccountId!)));
    final canEdit = isCreator && !isFrozen && !tx.accountMasked;
    final canCopy = canEdit && !isPersonalArchive && tx.type != 'refund';
    final canDelete =
        (isCreator || isTargetAccountOwner) &&
        !isFrozen &&
        !tx.accountMasked &&
        !isPersonalArchive;
    final refundStats = ctrl.refundStatsByOriginalId[tx.id];
    final alreadyRefundedCent = refundStats?.refundedCent ?? 0;
    final activeRefundCount = refundStats?.count ?? 0;
    final remainingRefundableCent = (tx.amountCent - alreadyRefundedCent).clamp(
      0,
      tx.amountCent,
    );
    final canRefund =
        tx.scope == 'ledger' &&
        tx.type == 'expense' &&
        !isFrozen &&
        activeRefundCount < TransactionRepository.maxRefundsPerOriginal;
    return (
      canRefund: canRefund,
      canCopy: canCopy,
      canEdit: canEdit,
      canDelete: canDelete,
      remainingRefundableCent: remainingRefundableCent,
    );
  }

  static Future<bool> confirmAndDelete(
    BuildContext context, {
    required CashewAppController controller,
    required LocalTransaction transaction,
  }) async {
    final activeRefunds = transaction.type == 'expense'
        ? controller.allTransactions
              .where(
                (t) =>
                    t.deletedAt == null &&
                    t.type == 'refund' &&
                    t.originalTransactionId == transaction.id,
              )
              .toList(growable: false)
        : const <LocalTransaction>[];
    final currentUserId = controller.activeSession?.userId;
    final hasOtherMemberRefund = activeRefunds.any(
      (r) => currentUserId != null && r.createdBy != currentUserId,
    );
    if (hasOtherMemberRefund) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('该支出存在其他成员创建的退款记录，请先由对方删除')),
        );
      }
      return false;
    }
    final message = activeRefunds.isNotEmpty
        ? '确认删除这笔账单？将同时删除 ${activeRefunds.length} 笔关联退款，账户余额与统计将立即重新计算。'
        : '确认删除这笔账单？删除后账户余额与统计将立即重新计算。';
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '删除账单',
      message: message,
      confirmLabel: '删除',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed || !context.mounted) return false;
    try {
      await controller.softDeleteTransactionOffline(transaction.id);
      return true;
    } on TransactionStorageException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return false;
    }
  }

  static Future<bool> openEdit(
    BuildContext context, {
    required CashewAppController controller,
    required LocalTransaction transaction,
  }) async {
    final isPersonalArchive =
        transaction.scope == 'user' && transaction.originTransactionId != null;
    if (isPersonalArchive) {
      // §5.4 Form 4: frozen amount/date/account/plan — dedicated note-only edit
      final editedNote = await showDialog<String>(
        context: context,
        builder: (_) =>
            _ArchiveNoteEditDialog(initialNote: transaction.note ?? ''),
      );
      var saved = false;
      if (editedNote != null && context.mounted) {
        try {
          await controller.updateTransactionOffline(
            transactionId: transaction.id,
            amountCent: transaction.amountCent,
            accountId: transaction.accountId!,
            bizDate: transaction.bizDate,
            bizTime: transaction.bizTime,
            note: editedNote,
          );
          saved = true;
        } on TransactionStorageException catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
      }
      return saved;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordTransactionScreen(
          controller: controller,
          editingTransaction: transaction,
        ),
      ),
    );
    return true;
  }

  static Future<void> openCopy(
    BuildContext context, {
    required CashewAppController controller,
    required LocalTransaction transaction,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordTransactionScreen(
          controller: controller,
          initialType: transaction.type,
          initialLedgerId: transaction.ledgerId,
          initialCategoryId: transaction.categoryId,
          initialAccountId: transaction.accountId,
          initialToAccountId: transaction.toAccountId,
          initialSavingPlanId: transaction.savingPlanId,
          initialAmountCent: transaction.amountCent,
          initialNote: transaction.note,
        ),
      ),
    );
  }

  static Future<void> openRefund(
    BuildContext context, {
    required CashewAppController controller,
    required LocalTransaction transaction,
    required int remainingRefundableCent,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _RefundEntrySheet(
        controller: controller,
        originalTx: transaction,
        remainingRefundableCent: remainingRefundableCent,
      ),
    );
  }

  @override
  State<BillDetailSheet> createState() => _BillDetailSheetState();
}

class _BillDetailSheetState extends State<BillDetailSheet> {
  bool _deleting = false;

  String _sourceLabel(String source) => switch (source) {
    'recurring' => '周期记账',
    'csv' || 'csv_import' => 'CSV导入',
    _ => '手动记账',
  };

  String _formatCreatedAt(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final sh = CashewClock.nowShanghai(dt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${sh.year}-${two(sh.month)}-${two(sh.day)} '
        '${two(sh.hour)}:${two(sh.minute)}';
  }

  Future<void> _onDelete() async {
    if (_deleting) return;
    setState(() => _deleting = true);
    final deleted = await BillDetailSheet.confirmAndDelete(
      context,
      controller: widget.controller,
      transaction: widget.transaction,
    );
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop();
    } else {
      setState(() => _deleting = false);
    }
  }

  Future<void> _onEdit() async {
    final tx = widget.transaction;
    final isPersonalArchive =
        tx.scope == 'user' && tx.originTransactionId != null;
    if (isPersonalArchive) {
      final saved = await BillDetailSheet.openEdit(
        context,
        controller: widget.controller,
        transaction: tx,
      );
      if (saved && mounted) Navigator.of(context).pop();
      return;
    }

    final nav = Navigator.of(context);
    nav.pop();
    await BillDetailSheet.openEdit(
      nav.context,
      controller: widget.controller,
      transaction: tx,
    );
  }

  Future<void> _onCopy() async {
    final nav = Navigator.of(context);
    final tx = widget.transaction;
    nav.pop();
    await BillDetailSheet.openCopy(
      nav.context,
      controller: widget.controller,
      transaction: tx,
    );
  }

  Future<void> _onRefund(int remainingRefundableCent) async {
    final nav = Navigator.of(context);
    nav.pop();
    await BillDetailSheet.openRefund(
      nav.context,
      controller: widget.controller,
      transaction: widget.transaction,
      remainingRefundableCent: remainingRefundableCent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    final tx = widget.transaction;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final isFrozen = tx.authorDetached;
    final isPersonalArchive =
        tx.scope == 'user' && tx.originTransactionId != null;
    final actions = BillDetailSheet.computeActions(ctrl, tx);
    final canCopy = actions.canCopy;
    final canEdit = actions.canEdit;
    final canDelete = actions.canDelete;
    final remainingRefundableCent = actions.remainingRefundableCent;
    final canRefund = actions.canRefund;

    final categoryById = {for (final c in ctrl.allCategories) c.id: c};
    final accountById = {for (final a in ctrl.accounts) a.id: a};
    late final txById = {for (final t in ctrl.allTransactions) t.id: t};

    final linkedRefunds = tx.type == 'expense'
        ? (ctrl.allTransactions
              .where(
                (t) =>
                    t.deletedAt == null &&
                    t.type == 'refund' &&
                    t.originalTransactionId == tx.id,
              )
              .toList(growable: false)
            ..sort((a, b) {
              final d = b.bizDate.compareTo(a.bizDate);
              if (d != 0) return d;
              final t = (b.bizTime ?? '').compareTo(a.bizTime ?? '');
              if (t != 0) return t;
              return b.createdAt.compareTo(a.createdAt);
            }))
        : const <LocalTransaction>[];
    final linkedRefundTotalCent = linkedRefunds.fold<int>(
      0,
      (sum, r) => sum + r.amountCent,
    );
    final linkedNetCent = tx.amountCent - linkedRefundTotalCent;
    final originalTx = tx.type == 'refund' && tx.originalTransactionId != null
        ? txById[tx.originalTransactionId!]
        : null;

    String categoryDisplay = '未分类';
    if (tx.type == 'transfer') {
      categoryDisplay = '账户互转';
    } else if (tx.type == 'refund') {
      final origCatId = tx.originalTransactionId != null
          ? txById[tx.originalTransactionId!]?.categoryId
          : null;
      final origName = origCatId != null
          ? categoryById[origCatId]?.name
          : tx.detachedCategoryName;
      categoryDisplay = origName != null ? '$origName · 退款' : '退款';
    } else if (tx.categoryId != null && categoryById[tx.categoryId!] != null) {
      categoryDisplay = categoryById[tx.categoryId!]!.name;
    } else if (tx.detachedCategoryName != null) {
      categoryDisplay = tx.detachedCategoryName!;
    }

    String accountFieldLabel;
    String accountDisplay;
    if (tx.type == 'transfer') {
      accountFieldLabel = '账户';
      final fromName =
          ctrl.displayAccountName(tx.accountId, ledgerId: tx.ledgerId) ??
          '转出账户';
      final toName =
          ctrl.displayAccountName(tx.toAccountId, ledgerId: tx.ledgerId) ??
          '转入账户';
      accountDisplay = '$fromName → $toName';
    } else {
      accountFieldLabel = switch (tx.type) {
        'income' => '收入账户',
        'refund' => '退款账户',
        _ => '支出账户',
      };
      if (tx.accountMasked) {
        accountDisplay = '他人账户';
      } else if (tx.authorDetached) {
        accountDisplay = '已退出成员';
      } else {
        accountDisplay =
            ctrl.displayAccountName(tx.accountId, ledgerId: tx.ledgerId) ??
            '未知账户';
      }
    }

    final (amountPrefix, amountColor) = switch (tx.type) {
      'expense' => ('-', colors.expense),
      'income' => ('+', colors.income),
      'refund' => ('', colors.refund),
      'transfer' => ('', colors.transfer),
      _ => ('', colors.ink),
    };

    final bizTimeDisplay = tx.bizTime != null && tx.bizTime!.isNotEmpty
        ? '${tx.bizDate} ${tx.bizTime}'
        : tx.bizDate;

    return Container(
      key: const Key('bill_detail_sheet'),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        bottomInset > 0 ? bottomInset + 10 : 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: 账单详情 + [退款] [复制] [修改] [删除]
            Row(
              children: [
                Expanded(
                  child: Text(
                    '账单详情',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.cjk(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                if (canRefund) ...[
                  _HeaderActionPill(
                    key: const Key('bill_detail_refund_btn'),
                    label: '退款',
                    textColor: colors.ink,
                    bgColor: colors.surfaceCard,
                    onTap: () => _onRefund(remainingRefundableCent),
                  ),
                  const SizedBox(width: 6),
                ],
                if (canCopy) ...[
                  _HeaderActionPill(
                    key: const Key('bill_detail_copy_btn'),
                    label: '复制',
                    textColor: colors.ink,
                    bgColor: colors.surfaceCard,
                    onTap: _onCopy,
                  ),
                  const SizedBox(width: 6),
                ],
                if (canEdit) ...[
                  _HeaderActionPill(
                    key: const Key('bill_detail_edit_btn'),
                    label: '修改',
                    textColor: colors.ink,
                    bgColor: colors.surfaceCard,
                    onTap: _onEdit,
                  ),
                  const SizedBox(width: 6),
                ],
                if (canDelete)
                  _HeaderActionPill(
                    key: const Key('bill_detail_delete_btn'),
                    label: '删除',
                    textColor: colors.expense,
                    bgColor: colors.expenseSoftBg,
                    onTap: _deleting ? null : _onDelete,
                  ),
              ],
            ),
            if (isFrozen || isPersonalArchive || tx.accountMasked) ...[
              const SizedBox(height: 8),
              Text(
                isFrozen
                    ? '已退出成员历史记录（冻结只读）'
                    : (isPersonalArchive
                          ? '已归档个人流水（金额/日期/账户冻结，仅可补充备注）'
                          : '他人记账记录（私有账户已脱敏，仅创建者可修改或删除）'),
                style: CashewTypography.caption(color: colors.ink3),
              ),
            ],
            const SizedBox(height: 14),

            // Main detail card
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(CashewRadius.card),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Column(
                children: [
                  if (linkedRefunds.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '金额',
                            style: CashewTypography.detailRow(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$amountPrefix${CashewMoneyFormat.formatCents(tx.amountCent)}',
                                  key: const Key('bill_detail_amount'),
                                  style: CashewTypography.numeric(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: amountColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  linkedNetCent >= 0
                                      ? '已退款 ${CashewMoneyFormat.formatCents(linkedRefundTotalCent)} · 实际支出 ${CashewMoneyFormat.formatCents(linkedNetCent)}'
                                      : '已退款 ${CashewMoneyFormat.formatCents(linkedRefundTotalCent)} · 实际支出 ¥0.00（退款收入 ${CashewMoneyFormat.formatCents(-linkedNetCent)}）',
                                  key: const Key('bill_detail_refund_summary'),
                                  textAlign: TextAlign.end,
                                  style: CashewTypography.caption(
                                    color: colors.ink3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _DetailRow(
                      label: '金额',
                      trailing: Text(
                        '$amountPrefix${CashewMoneyFormat.formatCents(tx.amountCent)}',
                        key: const Key('bill_detail_amount'),
                        style: CashewTypography.numeric(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: amountColor,
                        ),
                      ),
                    ),
                  _DetailDivider(),
                  _DetailRow(
                    label: '分类',
                    onTap:
                        (tx.categoryId != null ||
                            (tx.type == 'refund' &&
                                tx.originalTransactionId != null &&
                                txById[tx.originalTransactionId!]?.categoryId !=
                                    null))
                        ? () {
                            final targetCatId =
                                tx.categoryId ??
                                txById[tx.originalTransactionId!]?.categoryId;
                            final nav = Navigator.of(context);
                            nav.pop();
                            nav.push(
                              MaterialPageRoute<void>(
                                builder: (_) => BillSearchScreen(
                                  controller: ctrl,
                                  initialCategoryId: targetCatId,
                                  initialLedgerId: tx.ledgerId,
                                  initialIncludePersonal: tx.scope == 'user',
                                ),
                              ),
                            );
                          }
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            categoryDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.detailRow(
                              color: colors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: colors.ink3,
                        ),
                      ],
                    ),
                  ),
                  _DetailDivider(),
                  _DetailRow(
                    label: '来源',
                    trailing: Text(
                      _sourceLabel(tx.source),
                      key: const Key('bill_detail_source'),
                      style: CashewTypography.detailRow(color: colors.ink),
                    ),
                  ),
                  _DetailDivider(),
                  _DetailRow(
                    label: accountFieldLabel,
                    onTap:
                        (!tx.accountMasked &&
                            !isFrozen &&
                            tx.accountId != null &&
                            accountById.containsKey(tx.accountId!))
                        ? () {
                            final accId = tx.accountId!;
                            final nav = Navigator.of(context);
                            nav.pop();
                            nav.push(
                              MaterialPageRoute<void>(
                                builder: (_) => AssetDetailScreen(
                                  controller: ctrl,
                                  accountId: accId,
                                ),
                              ),
                            );
                          }
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            accountDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.detailRow(
                              color: colors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: colors.ink3,
                        ),
                      ],
                    ),
                  ),
                  _DetailDivider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '时间',
                          style: CashewTypography.detailRow(color: colors.ink),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                bizTimeDisplay,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.numeric(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: colors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '记录于 ${_formatCreatedAt(tx.createdAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.caption(
                                  color: colors.ink3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _DetailDivider(),
                  _DetailRow(
                    label: '备注',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        (tx.note != null && tx.note!.isNotEmpty)
                            ? tx.note!
                            : '无备注',
                        style: CashewTypography.captionMedium(
                          color: (tx.note != null && tx.note!.isNotEmpty)
                              ? colors.ink
                              : colors.ink3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (originalTx != null) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final origCat = originalTx.categoryId != null
                      ? categoryById[originalTx.categoryId!]
                      : null;
                  final origCatName =
                      origCat?.name ?? originalTx.detachedCategoryName ?? '支出';
                  final origAccName = originalTx.accountMasked
                      ? '他人账户'
                      : (originalTx.authorDetached
                            ? '已退出成员'
                            : (ctrl.displayAccountName(
                                    originalTx.accountId,
                                    ledgerId: originalTx.ledgerId,
                                  ) ??
                                  '未知账户'));
                  final origTitle =
                      (originalTx.note != null &&
                          originalTx.note!.trim().isNotEmpty)
                      ? '$origCatName · ${originalTx.note!.trim()}'
                      : origCatName;
                  return Container(
                    key: const Key('bill_detail_original_tx'),
                    decoration: BoxDecoration(
                      color: colors.surfaceCard,
                      borderRadius: BorderRadius.circular(CashewRadius.card),
                    ),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '原支出流水',
                          style: CashewTypography.labelMedium(
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          key: Key(
                            'bill_detail_original_tx_row_${originalTx.id}',
                          ),
                          onTap: () {
                            final nav = Navigator.of(context);
                            nav.pop();
                            BillDetailSheet.show(
                              nav.context,
                              controller: ctrl,
                              transaction: originalTx,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                CashewCategoryIcon(
                                  icon: origCat?.icon,
                                  name: origCatName,
                                  diameter: 36,
                                  size: 18,
                                  background: colors.expenseSoftBg,
                                  color: colors.expense,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        origTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CashewTypography.detailRow(
                                          color: colors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${originalTx.bizDate} · $origAccName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CashewTypography.caption(
                                          color: colors.ink3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '-${CashewMoneyFormat.formatCents(originalTx.amountCent)}',
                                  style: CashewTypography.billAmount(
                                    color: colors.expense,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: colors.ink3,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            if (linkedRefunds.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('bill_detail_linked_refunds'),
                decoration: BoxDecoration(
                  color: colors.surfaceCard,
                  borderRadius: BorderRadius.circular(CashewRadius.card),
                ),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '退款记录（${linkedRefunds.length} 笔）',
                      style: CashewTypography.labelMedium(color: colors.ink),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < linkedRefunds.length; i++) ...[
                      if (i > 0) _DetailDivider(),
                      Builder(
                        builder: (context) {
                          final r = linkedRefunds[i];
                          final accName =
                              ctrl.displayAccountName(
                                r.accountId,
                                ledgerId: r.ledgerId,
                              ) ??
                              '未知账户';
                          return InkWell(
                            key: Key('bill_detail_refund_row_${r.id}'),
                            onTap: () {
                              final nav = Navigator.of(context);
                              nav.pop();
                              BillDetailSheet.show(
                                nav.context,
                                controller: ctrl,
                                transaction: r,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r.note?.isNotEmpty == true
                                              ? r.note!
                                              : '退款',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CashewTypography.detailRow(
                                            color: colors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${r.bizDate} · $accName',
                                          style: CashewTypography.caption(
                                            color: colors.ink3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    CashewMoneyFormat.formatCents(r.amountCent),
                                    style: CashewTypography.billAmount(
                                      color: colors.refund,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: colors.ink3,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (bottomInset <= 0)
              Center(
                child: Container(
                  width: 134,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.homeIndicator,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderActionPill extends StatelessWidget {
  const _HeaderActionPill({
    super.key,
    required this.label,
    required this.textColor,
    required this.bgColor,
    this.onTap,
  });

  final String label;
  final Color textColor;
  final Color bgColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CashewRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(CashewRadius.pill),
        ),
        child: Text(
          label,
          style: CashewTypography.labelMedium(color: textColor),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.trailing, this.onTap});

  final String label;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final row = SizedBox(
      height: 52,
      child: Row(
        children: [
          Text(label, style: CashewTypography.detailRow(color: colors.ink)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

class _DetailDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(height: 1, color: context.cashewColors.divider);
  }
}

class _RefundEntrySheet extends StatefulWidget {
  const _RefundEntrySheet({
    required this.controller,
    required this.originalTx,
    required this.remainingRefundableCent,
  });

  final CashewAppController controller;
  final LocalTransaction originalTx;
  final int remainingRefundableCent;

  @override
  State<_RefundEntrySheet> createState() => _RefundEntrySheetState();
}

class _RefundEntrySheetState extends State<_RefundEntrySheet> {
  final CalculatorEngine _engine = CalculatorEngine();
  late final TextEditingController _noteCtrl;
  late String _bizDate;
  String? _bizTime;
  String? _accountId;
  String? _error;
  bool _saving = false;

  String? get _ledgerId =>
      widget.originalTx.ledgerId ?? widget.controller.selectedLedger?.id;

  ({
    List<LocalAccount> ownAccounts,
    List<LocalLedgerBoundAccount> memberAccounts,
  })
  get _selectable {
    final lid = _ledgerId;
    if (lid == null) {
      return (ownAccounts: const [], memberAccounts: const []);
    }
    return widget.controller.selectableAccountsForLedger(
      lid,
      allowMemberInflow: true,
    );
  }

  @override
  void initState() {
    super.initState();
    // Default refund amount starts at 0.00; users can tap 「填入剩余」 for one-tap fill.
    final today = widget.controller.todayBizDate;
    _bizDate = today.compareTo(widget.originalTx.bizDate) >= 0
        ? today
        : widget.originalTx.bizDate;
    _bizTime = CashewClock.nowBizTime();
    _noteCtrl = TextEditingController(text: widget.originalTx.note ?? '');
    _pickDefaultAccount();
  }

  void _fillRemaining() {
    if (widget.remainingRefundableCent <= 0) return;
    setState(() {
      _engine.setFromCents(widget.remainingRefundableCent);
      _error = null;
    });
  }

  void _pickDefaultAccount() {
    final sel = _selectable;
    final allIds = <String>{
      for (final a in sel.ownAccounts) a.id,
      for (final b in sel.memberAccounts) b.accountId,
    };
    if (widget.originalTx.accountId != null &&
        allIds.contains(widget.originalTx.accountId)) {
      _accountId = widget.originalTx.accountId;
    } else if (sel.ownAccounts.isNotEmpty) {
      _accountId = sel.ownAccounts.first.id;
    } else if (sel.memberAccounts.isNotEmpty) {
      _accountId = sel.memberAccounts.first.accountId;
    } else {
      _accountId = null;
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAccount() async {
    final lid = _ledgerId;
    final sel = _selectable;
    final picked = await RecordAccountPickerSheet.show(
      context,
      controller: widget.controller,
      accounts: sel.ownAccounts,
      memberAccounts: sel.memberAccounts,
      title: '选择退回账户',
      initialAccountId: _accountId,
      emptyMessage: '当前账本暂无绑定账户，请先前往账本详情绑定账户',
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
                setState(_pickDefaultAccount);
              }
            },
    );
    if (picked != null && mounted) {
      setState(() {
        _accountId = picked;
        _error = null;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await RecordDateTimePickerSheet.show(
      context,
      initialBizDate: _bizDate,
      initialBizTime: _bizTime,
    );
    if (picked != null && mounted) {
      if (picked.bizDate.compareTo(widget.originalTx.bizDate) < 0) {
        setState(() => _error = '退款日期不能早于原支出日期（${widget.originalTx.bizDate}）');
        return;
      }
      setState(() {
        _bizDate = picked.bizDate;
        _bizTime = picked.bizTime;
        _error = null;
      });
    }
  }

  void _onKeypadTap(String key) {
    setState(() {
      _engine.pressKey(key);
      _error = null;
    });
  }

  static String _calcErrorText(CalculatorError? err) {
    return switch (err) {
      CalculatorError.amountMustBePositive => '退款金额须大于 ¥0.00',
      CalculatorError.amountOverflow => '金额超出上限（¥999,999,999.99）',
      _ => '请输入有效退款金额',
    };
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_engine.hasPendingExpression) {
      setState(() {
        final eval = _engine.evaluateInPlace();
        if (!eval.isValid) {
          _error = _calcErrorText(eval.error);
        }
      });
      return;
    }
    final eval = _engine.evaluateForSave();
    if (!eval.isValid || eval.amountCent == null || eval.amountCent! <= 0) {
      setState(() => _error = _calcErrorText(eval.error));
      return;
    }
    if (_accountId == null) {
      setState(() => _error = '当前账本暂无绑定账户，请先选择或绑定退回账户');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.createRefundOffline(
        originalTransactionId: widget.originalTx.id,
        amountCent: eval.amountCent!,
        accountId: _accountId!,
        bizDate: _bizDate,
        bizTime: _bizTime,
        note: _noteCtrl.text.trim().isEmpty ? '退款' : _noteCtrl.text.trim(),
        ledgerId: _ledgerId,
      );
      if (mounted) Navigator.of(context).pop();
    } on TransactionStorageException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final original = widget.originalTx;
    final category = widget.controller.allCategories
        .where((c) => c.id == original.categoryId)
        .firstOrNull;
    final description = [
      category?.name ?? '支出',
      if (original.note?.trim().isNotEmpty == true) original.note!,
    ].join(' · ');
    final accountLabel =
        widget.controller.displayAccountName(_accountId, ledgerId: _ledgerId) ??
        '选择退回账户';

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final viewInsets = MediaQuery.viewInsetsOf(context);
        final keyboardOpen = viewInsets.bottom > 0;
        final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.92;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: Container(
            key: const Key('refund_entry_sheet'),
            decoration: BoxDecoration(
              color: colors.drawerFill,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(CashewRadius.sheetTop),
              ),
            ),
            padding: EdgeInsets.only(bottom: viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: colors.borderSubtle,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '发起退款',
                              style: CashewTypography.drawerTitle(
                                color: colors.ink,
                              ),
                            ),
                            CashewHeaderIconButton(
                              icon: Icons.close_rounded,
                              size: 40,
                              iconSize: 20,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.borderHairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '原支出：$description（${original.bizDate}）',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.labelMedium(
                                  color: colors.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.remainingRefundableCent > 0
                                          ? '原金额 ${CashewMoneyFormat.formatCents(widget.originalTx.amountCent)} · 剩余可退 ${CashewMoneyFormat.formatCents(widget.remainingRefundableCent)}'
                                          : '原金额 ${CashewMoneyFormat.formatCents(widget.originalTx.amountCent)} · 已全额退款（超额将计入退款收入）',
                                      style: CashewTypography.captionMedium(
                                        color: colors.income,
                                      ),
                                    ),
                                  ),
                                  if (widget.remainingRefundableCent > 0) ...[
                                    const SizedBox(width: 8),
                                    Material(
                                      color: colors.brandSoftBg,
                                      borderRadius: BorderRadius.circular(
                                        CashewRadius.pill,
                                      ),
                                      child: InkWell(
                                        key: const Key(
                                          'refund_fill_remaining_btn',
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          CashewRadius.pill,
                                        ),
                                        onTap: _fillRemaining,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          child: Text(
                                            '填入剩余',
                                            style: CashewTypography.cjk(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: colors.brandText,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: colors.borderHairline),
                          ),
                          child: Row(
                            children: [
                              Text(
                                'CNY',
                                style: CashewTypography.captionMedium(
                                  color: colors.ink3,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  key: const Key('refund_note_input'),
                                  controller: _noteCtrl,
                                  style: CashewTypography.body(
                                    color: colors.ink,
                                  ),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    border: InputBorder.none,
                                    hintText: '退款备注（可选）',
                                    hintStyle: CashewTypography.body(
                                      color: colors.inputPlaceholderOnWhite,
                                    ),
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '¥${_engine.displayText}',
                                key: const Key('refund_amount_display'),
                                style: CashewTypography.recordAmount(
                                  color: colors.income,
                                ).copyWith(fontSize: 22),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              InkWell(
                                key: const Key('refund_account_pill'),
                                onTap: _pickAccount,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 40,
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _accountId != null
                                        ? colors.incomeSoftBg
                                        : colors.expenseSoftBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '退回：$accountLabel ›',
                                    style: CashewTypography.captionMedium(
                                      color: _accountId != null
                                          ? colors.income
                                          : colors.expense,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                key: const Key('refund_date_pill'),
                                onTap: _pickDate,
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 40,
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '$_bizDate${_bizTime != null ? ' $_bizTime' : ''} ›',
                                    style: CashewTypography.captionMedium(
                                      color: colors.ink2,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            style: CashewTypography.captionMedium(
                              color: colors.expense,
                            ),
                          ),
                        ],
                        if (keyboardOpen) ...[
                          const SizedBox(height: 10),
                          CashewPrimaryButton(
                            key: const Key('refund_submit_btn'),
                            label: _saving ? '保存中' : '确认退款',
                            fullWidth: true,
                            borderRadius: 14,
                            isLoading: _saving,
                            onPressed: _submit,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!keyboardOpen)
                    CashewQianjiKeypad(
                      key: const Key('refund_custom_keypad'),
                      docked: true,
                      hasPendingExpression: _engine.hasPendingExpression,
                      saveLabel: _saving ? '保存中' : '保存',
                      saveKey: const Key('refund_submit_btn'),
                      secondaryLabel: '清零',
                      onSecondaryTap: () => setState(() {
                        _engine.clear();
                        _error = null;
                      }),
                      onKeyTap: _onKeypadTap,
                      onSave: _submit,
                      onSaveAndContinue: null,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArchiveNoteEditDialog extends StatefulWidget {
  const _ArchiveNoteEditDialog({required this.initialNote});

  final String initialNote;

  @override
  State<_ArchiveNoteEditDialog> createState() => _ArchiveNoteEditDialogState();
}

class _ArchiveNoteEditDialogState extends State<_ArchiveNoteEditDialog> {
  late final TextEditingController _noteCtrl = TextEditingController(
    text: widget.initialNote,
  );

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.cashewColors.surfaceCard,
      title: const Text('编辑归档流水备注'),
      content: TextField(
        key: const Key('archive_note_only_input'),
        controller: _noteCtrl,
        decoration: const InputDecoration(
          labelText: '备注（金额/日期/账户已冻结不可修改）',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('archive_note_only_save_btn'),
          onPressed: () => Navigator.of(context).pop(_noteCtrl.text),
          child: const Text('保存备注'),
        ),
      ],
    );
  }
}
