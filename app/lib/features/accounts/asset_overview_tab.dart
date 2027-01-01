import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_catalog.dart';
import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/credit_card_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import 'add_asset_flow.dart';
import 'asset_detail_screen.dart';
import 'balance_sheet_screen.dart';

/// 1:1 Figma restoration of `03 资产总览` (`3:467`) per `docs/design.md` §3.2, §4.2, §8.1.
/// Top header bar of the asset overview tab, pinned above the pull-to-refresh area.
class AssetOverviewTopBar extends StatelessWidget {
  const AssetOverviewTopBar({super.key, required this.controller});

  final CashewAppController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Row(
      children: [
        Expanded(
          child: Text(
            '资产',
            style: CashewTypography.pageTitle(color: colors.ink),
          ),
        ),
        CashewHeaderIconButton(
          key: const Key('asset_add_account_button'),
          icon: Icons.add_rounded,
          iconSize: 24,
          tooltip: '添加账户',
          onTap: () => launchAddAssetFlow(context, controller: controller),
        ),
      ],
    );
  }
}

class AssetOverviewTabView extends StatefulWidget {
  const AssetOverviewTabView({
    super.key,
    required this.controller,
    this.showTopHeader = true,
  });

  final CashewAppController controller;
  final bool showTopHeader;

  @override
  State<AssetOverviewTabView> createState() => _AssetOverviewTabViewState();
}

class _AssetOverviewTabViewState extends State<AssetOverviewTabView> {
  String? _openAccountId;
  ScrollPosition? _scrollPosition;

  CashewAppController get controller => widget.controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (nextPosition != _scrollPosition) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
      _scrollPosition = nextPosition;
      _scrollPosition?.isScrollingNotifier.addListener(_onScrollChanged);
    }
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _onScrollChanged() {
    if ((_scrollPosition?.isScrollingNotifier.value ?? false) &&
        _openAccountId != null) {
      setState(() => _openAccountId = null);
    }
  }

  void _setOpenAccount(String accountId, bool open) {
    if (open) {
      if (_openAccountId != accountId) {
        setState(() => _openAccountId = accountId);
      }
    } else if (_openAccountId == accountId) {
      setState(() => _openAccountId = null);
    }
  }

  String _mask(int cents) {
    if (controller.privacyMasked) return '****';
    return CashewMoneyFormat.formatCents(cents);
  }

  String _summaryAmount(int Function() total) {
    try {
      return _mask(total());
    } on AccountBalanceOverflow {
      return '金额超出范围';
    }
  }

  Widget _balanceSheetEntry(BuildContext context) => CashewFormCard(
    children: [
      CashewFormRow(
        key: const Key('asset_balance_sheet_entry'),
        label: '资产负债表',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BalanceSheetScreen(controller: controller),
          ),
        ),
        child: const SizedBox.shrink(),
      ),
    ],
  );

  void _openDetail(BuildContext context, LocalAccount acc) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AssetDetailScreen(controller: controller, accountId: acc.id),
      ),
    );
  }

  void _openEdit(BuildContext context, LocalAccount acc) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddEditAccountScreen(
          controller: controller,
          accountGroup: acc.accountGroup,
          subType: acc.subType,
          initialIconKey: acc.iconKey,
          existing: acc,
        ),
      ),
    );
  }

  bool _hasAccountReferences(String accountId) {
    final hasTx = controller.allTransactions.any(
      (t) => t.accountId == accountId || t.toAccountId == accountId,
    );
    if (hasTx) return true;
    final hasAdj = controller.accountAdjustments.any(
      (a) => a.accountId == accountId,
    );
    if (hasAdj) return true;
    final hasPlan = controller.savingPlans.any((p) => p.accountId == accountId);
    if (hasPlan) return true;
    final hasRecurring = controller.recurringTasks.any(
      (r) =>
          r.txnTemplate.accountId == accountId ||
          r.txnTemplate.toAccountId == accountId,
    );
    return hasRecurring;
  }

  Future<void> _offerArchiveInstead(
    BuildContext context,
    LocalAccount acc,
  ) async {
    if (acc.archivedAt != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('该账户已被引用，无法删除')));
      return;
    }
    final activeBoundPlans = controller.savingPlans
        .where(
          (p) =>
              p.accountId == acc.id &&
              p.status == 'active' &&
              p.deletedAt == null,
        )
        .toList(growable: false);
    final hasPlans = activeBoundPlans.isNotEmpty;
    final message = hasPlans
        ? '「${acc.name}」已被引用，且关联了 ${activeBoundPlans.length} 个进行中的存钱计划。'
              '归档账户将同时归档这些关联存钱计划以保留历史数据，是否继续？'
        : '「${acc.name}」已被流水、对账调整、存钱计划或周期任务引用，仅可归档以保留历史数据。是否立即归档？';
    final confirmArchive = await showCashewConfirmDialog(
      context: context,
      title: '无法删除账户',
      message: message,
      confirmLabel: hasPlans ? '同时归档' : '归档',
      tone: CashewConfirmTone.warning,
      icon: Icons.archive_outlined,
    );
    if (!confirmArchive || !context.mounted) return;
    try {
      if (hasPlans) {
        await controller.archiveAccountWithBoundPlans(
          accountId: acc.id,
          archiveBoundPlans: true,
        );
      } else {
        await controller.archiveAccountOffline(acc.id);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              hasPlans
                  ? '已归档「${acc.name}」及 ${activeBoundPlans.length} 个关联存钱计划'
                  : '已归档「${acc.name}」',
            ),
          ),
        );
      }
    } on AccountStorageException catch (e) {
      if (!context.mounted) return;
      if (e.errorCode == 'ACCOUNT_HAS_ACTIVE_SAVING_PLAN' && !hasPlans) {
        final cascade = await showCashewConfirmDialog(
          context: context,
          title: '存在关联存钱计划',
          message: '「${acc.name}」仍关联进行中的存钱计划，是否同时归档该账户与关联存钱计划？',
          confirmLabel: '同时归档',
          tone: CashewConfirmTone.warning,
          icon: Icons.archive_outlined,
        );
        if (cascade && context.mounted) {
          await controller.archiveAccountWithBoundPlans(
            accountId: acc.id,
            archiveBoundPlans: true,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('已归档「${acc.name}」及关联存钱计划')),
            );
          }
        }
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _confirmDelete(BuildContext context, LocalAccount acc) async {
    if (_hasAccountReferences(acc.id)) {
      await _offerArchiveInstead(context, acc);
      return;
    }
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '删除账户',
      message: '确认删除「${acc.name}」？删除后无法恢复。',
      confirmLabel: '删除',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await controller.deleteAccountOffline(acc.id, hasReferences: false);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已删除「${acc.name}」')));
      }
    } on AccountStorageException catch (e) {
      if (!context.mounted) return;
      if (e.errorCode == 'ENTITY_REFERENCED_ARCHIVE_ONLY') {
        await _offerArchiveInstead(context, acc);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _restoreArchived(BuildContext context, LocalAccount acc) async {
    try {
      await controller.restoreAccountOffline(acc.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已恢复「${acc.name}」')));
      }
    } on AccountStorageException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  List<CashewSwipeAction> _buildAccountActions(
    BuildContext context,
    LocalAccount acc,
  ) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      if (acc.archivedAt != null)
        CashewSwipeAction(
          key: Key('asset_swipe_restore_${acc.id}'),
          icon: Icons.restore_rounded,
          label: '恢复',
          backgroundColor: isDark ? const Color(0xFF059669) : colors.income,
          onTap: () => _restoreArchived(context, acc),
        ),
      CashewSwipeAction(
        key: Key('asset_swipe_edit_${acc.id}'),
        icon: Icons.edit_outlined,
        label: '修改',
        backgroundColor: isDark ? const Color(0xFF2563EB) : colors.brandText,
        onTap: () => _openEdit(context, acc),
      ),
      CashewSwipeAction(
        key: Key('asset_swipe_delete_${acc.id}'),
        icon: Icons.delete_outline_rounded,
        label: '删除',
        backgroundColor: isDark ? const Color(0xFFDC2626) : colors.expense,
        onTap: () => _confirmDelete(context, acc),
      ),
    ];
  }

  void _openInterestFreeRanking(
    BuildContext context,
    List<InterestFreeRankingItem> ranking,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        return CashewBottomSheetShell(
          title: '今日免息排行（估算）',
          onClose: () => Navigator.of(ctx).pop(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < ranking.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: i == 0
                        ? colors.brandSoftBg
                        : colors.surfaceMuted,
                    child: Text(
                      '${i + 1}',
                      style: CashewTypography.numeric(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: i == 0 ? colors.brandText : colors.ink2,
                      ),
                    ),
                  ),
                  title: Text(
                    ranking[i].accountName,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  subtitle: Text(
                    '出账日每月 ${ranking[i].statementDay} 日 · 还款日 ${ranking[i].dueDate}',
                    style: CashewTypography.caption(color: colors.ink3),
                  ),
                  trailing: Text(
                    '${ranking[i].interestFreeDaysToday}天',
                    style: CashewTypography.numeric(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.brandText,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final accounts = controller.accounts;
    final NetWorthOverview overview;
    try {
      overview = controller.netWorthOverview;
    } on AccountBalanceOverflow {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showTopHeader) ...[
            Text('资产', style: CashewTypography.pageTitle(color: colors.ink)),
            const SizedBox(height: 16),
          ],
          const CashewGlassCard(child: Text('金额超出可汇总范围')),
          const SizedBox(height: 12),
          _balanceSheetEntry(context),
        ],
      );
    }
    final creditMetrics = controller.creditCardMetricsById;
    final ranking = controller.interestFreeRanking;

    final activeAccounts = accounts.where((a) => a.archivedAt == null).toList();
    final archivedAccounts = accounts
        .where((a) => a.archivedAt != null)
        .toList();

    final creditAccounts = activeAccounts
        .where((a) => a.accountGroup == AccountCatalog.groupCredit)
        .toList();
    final fundAccounts = activeAccounts
        .where((a) => a.accountGroup == AccountCatalog.groupFund)
        .toList();
    final investmentAccounts = activeAccounts
        .where((a) => a.accountGroup == AccountCatalog.groupInvestment)
        .toList();

    final creditCollapsed = controller.isAssetGroupCollapsed('credit');
    final fundCollapsed = controller.isAssetGroupCollapsed('fund');
    final investmentCollapsed = controller.isAssetGroupCollapsed('investment');
    final archivedCollapsed = controller.isAssetGroupCollapsed('archived');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTopHeader) ...[
          AssetOverviewTopBar(controller: controller),
          const SizedBox(height: 16),
        ],

        // Net Worth Glass Card (`净资产 👁` + total assets / liabilities)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(CashewRadius.card),
            boxShadow: [
              BoxShadow(
                color: colors.shadowAmbient,
                offset: const Offset(0, 4),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            children: [
              InkWell(
                key: const Key('asset_privacy_eye_button'),
                onTap: controller.togglePrivacyMasked,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '净资产',
                        style: CashewTypography.cjk(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: colors.ink2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        controller.privacyMasked
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 21,
                        color: colors.ink3,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _summaryAmount(() => overview.netWorthCent),
                  key: const Key('asset_net_worth_value'),
                  style: CashewTypography.heroBalance(color: colors.ink),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '总资产',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _summaryAmount(() => overview.totalAssetsCent),
                          key: const Key('asset_total_assets_value'),
                          style: CashewTypography.billAmount(color: colors.ink),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 28, color: colors.divider),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '总负债',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _summaryAmount(() => overview.totalLiabilitiesCent),
                          key: const Key('asset_total_liabilities_value'),
                          style: CashewTypography.billAmount(color: colors.ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _balanceSheetEntry(context),
        const SizedBox(height: 12),

        if (activeAccounts.isEmpty && archivedAccounts.isEmpty)
          CashewGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
            child: Column(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 38,
                  color: colors.ink3,
                ),
                const SizedBox(height: 8),
                Text(
                  '还没有个人账户',
                  style: CashewTypography.billTitle(color: colors.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  '点击右上角「+」添加资金、信用卡或投资理财账户',
                  style: CashewTypography.caption(color: colors.ink3),
                ),
              ],
            ),
          ),

        // Credit Cards Group (`信用卡` + 今日免息 banner + progress bars)
        if (creditAccounts.isNotEmpty) ...[
          _GroupContainer(
            title: '信用卡',
            totalText: _summaryAmount(
              () =>
                  _sumIncluded(creditAccounts, overview.balanceCentByAccountId),
            ),
            collapsed: creditCollapsed,
            onToggle: () => controller.toggleAssetGroupCollapsed('credit'),
            child: Column(
              children: [
                if (ranking.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: InkWell(
                      key: const Key('asset_interest_free_banner'),
                      onTap: () => _openInterestFreeRanking(context, ranking),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.credit_card_rounded,
                              size: 16,
                              color: colors.brandIcon,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '今日免息',
                              style: CashewTypography.labelMedium(
                                color: colors.ink,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${ranking.first.accountName} ${ranking.first.interestFreeDaysToday}天',
                              style: CashewTypography.labelMedium(
                                color: colors.ink,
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
                  ),
                ],
                for (var i = 0; i < creditAccounts.length; i++)
                  CashewSwipeActionRow(
                    actionWidth: 68,
                    isOpen: _openAccountId == creditAccounts[i].id,
                    onOpenChanged: (open) =>
                        _setOpenAccount(creditAccounts[i].id, open),
                    actions: _buildAccountActions(context, creditAccounts[i]),
                    child: _CreditCardRow(
                      account: creditAccounts[i],
                      balanceText: _mask(
                        overview.balanceCentByAccountId[creditAccounts[i].id] ??
                            creditAccounts[i].openingBalanceCent,
                      ),
                      metrics: creditMetrics[creditAccounts[i].id],
                      privacyMasked: controller.privacyMasked,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        i == 0 ? 6 : 7,
                        16,
                        i == creditAccounts.length - 1 ? 14 : 7,
                      ),
                      onTap: () => _openDetail(context, creditAccounts[i]),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Fund Group (`资金`)
        if (fundAccounts.isNotEmpty) ...[
          _GroupContainer(
            title: '资金',
            totalText: _summaryAmount(
              () => _sumIncluded(fundAccounts, overview.balanceCentByAccountId),
            ),
            collapsed: fundCollapsed,
            onToggle: () => controller.toggleAssetGroupCollapsed('fund'),
            child: Column(
              children: [
                for (var i = 0; i < fundAccounts.length; i++)
                  CashewSwipeActionRow(
                    actionWidth: 68,
                    isOpen: _openAccountId == fundAccounts[i].id,
                    onOpenChanged: (open) =>
                        _setOpenAccount(fundAccounts[i].id, open),
                    actions: _buildAccountActions(context, fundAccounts[i]),
                    child: _StandardAccountRow(
                      account: fundAccounts[i],
                      balanceText: _mask(
                        overview.balanceCentByAccountId[fundAccounts[i].id] ??
                            fundAccounts[i].openingBalanceCent,
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        9,
                        16,
                        i == fundAccounts.length - 1 ? 14 : 9,
                      ),
                      onTap: () => _openDetail(context, fundAccounts[i]),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Investment Group (`投资理财`)
        if (investmentAccounts.isNotEmpty) ...[
          _GroupContainer(
            title: '投资理财',
            totalText: _summaryAmount(
              () => _sumIncluded(
                investmentAccounts,
                overview.balanceCentByAccountId,
              ),
            ),
            collapsed: investmentCollapsed,
            onToggle: () => controller.toggleAssetGroupCollapsed('investment'),
            child: Column(
              children: [
                for (var i = 0; i < investmentAccounts.length; i++)
                  CashewSwipeActionRow(
                    actionWidth: 68,
                    isOpen: _openAccountId == investmentAccounts[i].id,
                    onOpenChanged: (open) =>
                        _setOpenAccount(investmentAccounts[i].id, open),
                    actions: _buildAccountActions(
                      context,
                      investmentAccounts[i],
                    ),
                    child: _StandardAccountRow(
                      account: investmentAccounts[i],
                      balanceText: _mask(
                        overview.balanceCentByAccountId[
                                investmentAccounts[i].id] ??
                            investmentAccounts[i].openingBalanceCent,
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        9,
                        16,
                        i == investmentAccounts.length - 1 ? 14 : 9,
                      ),
                      onTap: () =>
                          _openDetail(context, investmentAccounts[i]),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Archived Accounts Group (`已归档账户`)
        if (archivedAccounts.isNotEmpty)
          _GroupContainer(
            title: '已归档账户（${archivedAccounts.length}）',
            totalText: _summaryAmount(
              () => _sumIncluded(
                archivedAccounts,
                overview.balanceCentByAccountId,
              ),
            ),
            collapsed: archivedCollapsed,
            onToggle: () => controller.toggleAssetGroupCollapsed('archived'),
            child: Column(
              children: [
                for (var i = 0; i < archivedAccounts.length; i++)
                  CashewSwipeActionRow(
                    actionWidth: 68,
                    isOpen: _openAccountId == archivedAccounts[i].id,
                    onOpenChanged: (open) =>
                        _setOpenAccount(archivedAccounts[i].id, open),
                    actions: _buildAccountActions(context, archivedAccounts[i]),
                    child: _StandardAccountRow(
                      account: archivedAccounts[i],
                      balanceText: _mask(
                        overview.balanceCentByAccountId[archivedAccounts[i]
                                .id] ??
                            archivedAccounts[i].openingBalanceCent,
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        9,
                        16,
                        i == archivedAccounts.length - 1 ? 14 : 9,
                      ),
                      onTap: () => _openDetail(context, archivedAccounts[i]),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static int _sumIncluded(List<LocalAccount> list, Map<String, int> balances) {
    var sum = BigInt.zero;
    for (final a in list) {
      if (a.includeInNetWorth) {
        sum += BigInt.from(balances[a.id] ?? 0);
      }
    }
    return AccountBalanceOverflow.checkedCents(sum);
  }
}

class _GroupContainer extends StatelessWidget {
  const _GroupContainer({
    required this.title,
    required this.totalText,
    required this.collapsed,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String totalText;
  final bool collapsed;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(CashewRadius.card),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(CashewRadius.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, collapsed ? 14 : 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: CashewTypography.drawerTitle(color: colors.ink),
                      ),
                    ),
                    Text(
                      totalText,
                      style: CashewTypography.billAmount(color: colors.ink),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      collapsed
                          ? Icons.arrow_right_rounded
                          : Icons.arrow_drop_down_rounded,
                      size: 18,
                      color: colors.ink2,
                    ),
                  ],
                ),
              ),
            ),
            if (!collapsed) child,
          ],
        ),
      ),
    );
  }
}

class _CreditCardRow extends StatelessWidget {
  const _CreditCardRow({
    required this.account,
    required this.balanceText,
    required this.metrics,
    required this.privacyMasked,
    required this.padding,
    required this.onTap,
  });

  final LocalAccount account;
  final String balanceText;
  final CreditCardDerivedMetrics? metrics;
  final bool privacyMasked;
  final EdgeInsetsGeometry padding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;

    final statusText = metrics?.statementStatusText(maskAmounts: privacyMasked);
    final statusColor = metrics?.isPaymentUrgent == true
        ? colors.expense
        : metrics?.isPendingSplit == true
        ? colors.pending
        : (metrics?.statementDueCent ?? 0) > 0 && metrics?.remainingDueCent == 0
        ? colors.income
        : colors.ink3;
    final availCent = metrics?.availableCreditCent;
    final availRatio = (metrics != null && metrics!.creditLimitCent != null)
        ? (1.0 - metrics!.usageRatio).clamp(0.0, 1.0)
        : 1.0;

    return InkWell(
      key: Key('asset_row_${account.id}'),
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: CashewAccountIcon(
                iconKey: account.iconKey,
                subType: account.subType,
                size: 34,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                      ),
                      Text(
                        balanceText,
                        style: CashewTypography.billAmount(color: colors.ink),
                      ),
                    ],
                  ),
                  if (availCent != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        height: 6,
                        child: Stack(
                          children: [
                            Container(color: colors.surfaceMuted),
                            FractionallySizedBox(
                              widthFactor: availRatio,
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: metrics?.isOverLimit == true
                                      ? null
                                      : colors.primaryHorizontalGradient,
                                  color: metrics?.isOverLimit == true
                                      ? colors.expense
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: statusText == null
                              ? const SizedBox.shrink()
                              : Text(
                                  statusText,
                                  key: Key(
                                    'credit_statement_status_${account.id}',
                                  ),
                                  maxLines: 2,
                                  style: CashewTypography.caption(
                                    color: statusColor,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          privacyMasked
                              ? '可用: ****'
                              : '可用: ${CashewMoneyFormat.formatCents(availCent)}',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ),
                  ] else if (statusText != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      statusText,
                      key: Key('credit_statement_status_${account.id}'),
                      style: CashewTypography.caption(color: statusColor),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StandardAccountRow extends StatelessWidget {
  const _StandardAccountRow({
    required this.account,
    required this.balanceText,
    required this.padding,
    required this.onTap,
  });

  final LocalAccount account;
  final String balanceText;
  final EdgeInsetsGeometry padding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;

    return InkWell(
      key: Key('asset_row_${account.id}'),
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            CashewAccountIcon(
              iconKey: account.iconKey,
              subType: account.subType,
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                      ),
                      if (!account.includeInNetWorth) ...[
                        const SizedBox(width: 6),
                        Text(
                          '不计总资产',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ],
                  ),
                  if (account.note != null && account.note!.isNotEmpty)
                    Text(
                      account.note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.caption(color: colors.ink3),
                    ),
                ],
              ),
            ),
            Text(
              balanceText,
              style: CashewTypography.billAmount(color: colors.ink),
            ),
          ],
        ),
      ),
    );
  }
}
