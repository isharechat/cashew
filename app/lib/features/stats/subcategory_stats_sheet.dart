import 'package:material_ui/material_ui.dart';

import '../../core/domain/category_icon_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/domain/statistics_engine.dart';
import '../../core/storage/cashew_database.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../transactions/bill_detail_sheet.dart';
import '../transactions/bill_home_tab.dart';
import 'category_donut_chart.dart';

/// Bottom sheet displaying level-2 subcategory donut statistics for a selected
/// level-1 category, matching Figma `04B 二级分类统计 · 底部抽屉` (`45:14082` / `45:14161`).
///
/// Tapping any slice or subcategory row opens a home-style day-grouped bill list
/// bottom sheet reusing [BillDayGroupCard].
class SubcategoryStatsSheet extends StatelessWidget {
  const SubcategoryStatsSheet({
    super.key,
    required this.controller,
    required this.item,
    required this.periodLabel,
    required this.kind,
  });

  final CashewAppController controller;
  final CategoryStatItem item;
  final String periodLabel;
  final String kind; // 'expense' | 'income'

  static Future<void> show(
    BuildContext context, {
    required CashewAppController controller,
    required CategoryStatItem item,
    required String periodLabel,
    required String kind,
  }) {
    return showCashewBottomSheet<void>(
      context: context,
      builder: (_) => SubcategoryStatsSheet(
        controller: controller,
        item: item,
        periodLabel: periodLabel,
        kind: kind,
      ),
    );
  }

  void _openSubcategoryBills(BuildContext context, CategoryStatSubItem sub) {
    final title = sub.isDirectToRoot ? item.name : sub.name;
    final txIds = {for (final tx in sub.transactions) tx.id};
    showCashewBottomSheet<void>(
      context: context,
      builder: (_) => _SubcategoryBillsSheet(
        controller: controller,
        title: title,
        transactionIds: txIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kindLabel = kind == 'expense' ? '支出' : '收入';

    final positiveSubs = item.subItems
        .where((s) => s.amountCent > 0)
        .toList(growable: false);
    final negativeSubs = item.subItems
        .where((s) => s.amountCent < 0)
        .toList(growable: false);
    final positiveTotalCent = positiveSubs.fold<int>(
      0,
      (sum, s) => sum + s.amountCent,
    );

    final slices = [
      for (var i = 0; i < positiveSubs.length; i++)
        CategoryDonutSlice(
          name: positiveSubs[i].name,
          ratio: positiveTotalCent > 0
              ? positiveSubs[i].amountCent / positiveTotalCent
              : 0.0,
          color: CategoryIconCatalog.chartColorAt(i),
        ),
    ];

    final cardBorder = isDark
        ? Border.all(color: colors.borderHairline, width: 1)
        : null;
    final cardShadow = isDark
        ? null
        : [
            BoxShadow(
              color: colors.shadowAmbient,
              offset: const Offset(0, 4),
              blurRadius: 14,
            ),
          ];

    return CashewBottomSheetShell(
      title: '${item.name}-子类统计',
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      onClose: () => Navigator.of(context).pop(),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: colors.surfaceCard,
              borderRadius: BorderRadius.circular(CashewRadius.card),
              border: cardBorder,
              boxShadow: cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CategoryDonutChart(
                  key: const Key('stats_subcategory_donut'),
                  slices: slices,
                  height: 186,
                  centerLabel: item.netAmountCent < 0
                      ? '净退款'
                      : '${item.name}$kindLabel',
                  centerValue: CashewMoneyFormat.formatCents(
                    item.netAmountCent,
                  ),
                  centerValueKey: const Key('stats_subcategory_center_total'),
                  onSliceTap: (index) =>
                      _openSubcategoryBills(context, positiveSubs[index]),
                ),
                const SizedBox(height: 12),
                if (positiveSubs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      item.netAmountCent < 0
                          ? '当前分类期间内净退款，暂无正向占比'
                          : '当前分类暂无二级明细数据',
                      textAlign: TextAlign.center,
                      style: CashewTypography.caption(color: colors.ink3),
                    ),
                  )
                else
                  for (var i = 0; i < positiveSubs.length; i++)
                    _SubcategoryRankRow(
                      sub: positiveSubs[i],
                      ratio: positiveTotalCent > 0
                          ? positiveSubs[i].amountCent / positiveTotalCent
                          : 0.0,
                      color: CategoryIconCatalog.chartColorAt(i),
                      onTap: () =>
                          _openSubcategoryBills(context, positiveSubs[i]),
                    ),
                if (negativeSubs.isNotEmpty) ...[
                  Divider(height: 20, color: colors.divider),
                  Text(
                    '净退款子类（不计入占比）',
                    style: CashewTypography.captionMedium(color: colors.ink3),
                  ),
                  const SizedBox(height: 6),
                  for (final neg in negativeSubs)
                    _NegativeSubRow(
                      sub: neg,
                      onTap: () => _openSubcategoryBills(context, neg),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubcategoryBillsSheet extends StatefulWidget {
  const _SubcategoryBillsSheet({
    required this.controller,
    required this.title,
    required this.transactionIds,
  });

  final CashewAppController controller;
  final String title;
  final Set<String> transactionIds;

  @override
  State<_SubcategoryBillsSheet> createState() => _SubcategoryBillsSheetState();
}

class _SubcategoryBillsSheetState extends State<_SubcategoryBillsSheet> {
  String? _openTxId;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: widget.title,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      onClose: () => Navigator.of(context).pop(),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) {
            final txById = {for (final tx in ctrl.allTransactions) tx.id: tx};
            final refundedByOriginalId = BillDayGroupCard.computeRefundedTotals(
              ctrl.allTransactions,
            );
            final categoryById = {for (final c in ctrl.allCategories) c.id: c};
            final accountById = {for (final a in ctrl.accounts) a.id: a};

            final items =
                <LocalTransaction>[
                  for (final id in widget.transactionIds)
                    if (txById[id] != null && txById[id]!.deletedAt == null)
                      txById[id]!,
                ]..sort((a, b) {
                  final d = b.bizDate.compareTo(a.bizDate);
                  if (d != 0) return d;
                  final t = (b.bizTime ?? '').compareTo(a.bizTime ?? '');
                  if (t != 0) return t;
                  return b.createdAt.compareTo(a.createdAt);
                });

            if (items.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  '暂无账单记录',
                  textAlign: TextAlign.center,
                  style: CashewTypography.caption(color: colors.ink3),
                ),
              );
            }

            final grouped = <String, List<LocalTransaction>>{};
            for (final tx in items) {
              grouped.putIfAbsent(tx.bizDate, () => []).add(tx);
            }
            final dates = grouped.keys.toList(growable: false);

            return ListView.builder(
              key: const Key('stats_subcategory_bills_list'),
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: dates.length,
              itemBuilder: (context, index) {
                final date = dates[index];
                final dayTxns = grouped[date]!;
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == dates.length - 1 ? 0 : 10,
                  ),
                  child: BillDayGroupCard(
                    dayLabel: BillDayGroupCard.formatDayHeader(
                      date,
                      ctrl.todayBizDate,
                    ),
                    transactions: dayTxns,
                    categoryById: categoryById,
                    accountById: accountById,
                    txById: txById,
                    refundedByOriginalId: refundedByOriginalId,
                    todayBizDate: ctrl.todayBizDate,
                    actionController: ctrl,
                    openTxId: _openTxId,
                    onOpenTxChanged: (txId, open) {
                      if (!mounted) return;
                      setState(() {
                        if (open) {
                          _openTxId = txId;
                        } else if (_openTxId == txId) {
                          _openTxId = null;
                        }
                      });
                    },
                    onTapTransaction: (tx) => BillDetailSheet.show(
                      context,
                      controller: ctrl,
                      transaction: tx,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _SubcategoryRankRow extends StatelessWidget {
  const _SubcategoryRankRow({
    required this.sub,
    required this.ratio,
    required this.color,
    required this.onTap,
  });

  final CategoryStatSubItem sub;
  final double ratio;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final pctStr = '${(ratio * 100).toStringAsFixed(1)}%';
    return InkWell(
      key: Key('stats_sub_row_${sub.categoryId}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Row(
          children: [
            CashewCategoryIcon(
              icon: sub.icon,
              name: sub.name,
              size: 17,
              diameter: 34,
              color: Colors.white,
              background: color,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                sub.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.billTitle(
                                  color: colors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              pctStr,
                              style: CashewTypography.caption(
                                color: colors.ink3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        CashewMoneyFormat.formatCents(sub.amountCent),
                        style: CashewTypography.billAmount(color: colors.ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 6,
                      child: Stack(
                        children: [
                          Container(color: colors.surfaceMuted),
                          FractionallySizedBox(
                            widthFactor: ratio.clamp(0.03, 1.0),
                            child: Container(color: color),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NegativeSubRow extends StatelessWidget {
  const _NegativeSubRow({required this.sub, required this.onTap});

  final CategoryStatSubItem sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      key: Key('stats_sub_row_${sub.categoryId}'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Row(
          children: [
            Expanded(
              child: Text(
                sub.name,
                style: CashewTypography.billTitle(color: colors.ink),
              ),
            ),
            Text(
              CashewMoneyFormat.formatCents(sub.amountCent),
              style: CashewTypography.billAmount(color: colors.income),
            ),
          ],
        ),
      ),
    );
  }
}
