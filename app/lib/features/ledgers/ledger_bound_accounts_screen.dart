import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/network/cashew_api_client.dart';
import '../../core/storage/cashew_database.dart';
import '../../core/sync/sync.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../transactions/record_transaction_screen.dart';

/// Screen `24A 账本详情 · 绑定账户管理` (`42:12803`).
///
/// Manages M:N accounts bound to a ledger:
/// - Any active member can bind/unbind their own active personal accounts.
/// - Ledger `owner` can additionally unbind other members' accounts.
/// - Other members' bound accounts are read-only with real server-computed
///   balances and credit limits, supporting inflows only.
class LedgerBoundAccountsScreen extends StatefulWidget {
  const LedgerBoundAccountsScreen({
    super.key,
    required this.controller,
    required this.ledgerId,
  });

  final CashewAppController controller;
  final String ledgerId;

  @override
  State<LedgerBoundAccountsScreen> createState() =>
      _LedgerBoundAccountsScreenState();
}

class _LedgerBoundAccountsScreenState extends State<LedgerBoundAccountsScreen> {
  bool _loading = false;
  bool _mutating = false;
  String? _openAccountId;

  @override
  void initState() {
    super.initState();
    _prefetchBoundAccounts();
  }

  Future<void> _prefetchBoundAccounts() async {
    try {
      await widget.controller.refreshLedgerBoundAccounts(widget.ledgerId);
    } catch (_) {
      // Offline fallback: display cached local_ledger_bound_accounts rows.
    }
  }

  Future<SyncResult?> _refresh() async {
    if (_loading) return null;
    setState(() => _loading = true);
    SyncResult? result;
    try {
      result = await widget.controller.syncNow();
      if (!result.succeeded) {
        try {
          await widget.controller.refreshLedgerBoundAccounts(widget.ledgerId);
        } catch (_) {
          // Offline fallback: keep cached local_ledger_bound_accounts rows.
        }
      }
    } catch (_) {
      // Offline fallback: display cached local_ledger_bound_accounts rows.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    return result;
  }

  LocalLedger? get _ledger {
    for (final l in widget.controller.ledgers) {
      if (l.id == widget.ledgerId) return l;
    }
    return null;
  }

  Future<void> _openHelpSheet() {
    return showCashewHelpSheet(
      context: context,
      title: '绑定账户说明',
      items: const [
        CashewHelpItem(
          icon: Icons.link_rounded,
          title: '绑定账户',
          description:
              '点击右上角「＋」选择本人未归档的账户。一个账户可绑定多个账本；没有可选账户时，可先到资产页添加。绑定与解绑需要联网。',
        ),
        CashewHelpItem(
          icon: Icons.edit_note_rounded,
          title: '本账本记账',
          description: '记账、退款与周期任务只能选择当前账本已绑定的未归档账户。支出和转出仅限本人账户。',
        ),
        CashewHelpItem(
          icon: Icons.group_outlined,
          title: '成员账户',
          description: '成员可查看绑定账户的真实余额、信用额度及本账本内流水，并向其转账、记入收入或退回退款；不能编辑、归档、对账、支出或转出。成员账户不计入你的净资产。',
        ),
        CashewHelpItem(
          icon: Icons.link_off_rounded,
          title: '解绑账户',
          description: '左滑本人账户可解绑，账本所有者还可左滑移除其他成员的绑定。解绑不影响已有流水与余额，相关周期任务会暂停。',
        ),
      ],
    );
  }

  Future<void> _openBindOwnAccountSheet() async {
    final boundIds = widget.controller
        .boundAccountsForLedger(widget.ledgerId)
        .map((b) => b.accountId)
        .toSet();
    final unboundOwn = widget.controller.accounts
        .where(
          (a) =>
              a.archivedAt == null &&
              a.deletedAt == null &&
              // 投资理财账户不可绑定到账本（docs/design.md §5.3）。
              a.accountGroup != 'investment' &&
              !boundIds.contains(a.id),
        )
        .toList(growable: false);

    final picked = await showCashewBottomSheet<LocalAccount>(
      context: context,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        final overview = widget.controller.netWorthOverview;
        return CashewBottomSheetShell(
          title: '选择要绑定的账户',
          onClose: () => Navigator.of(ctx).pop(),
          child: unboundOwn.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    '暂无可绑定账户',
                    textAlign: TextAlign.center,
                    style: CashewTypography.body(color: colors.ink3),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final acc in unboundOwn)
                      ListTile(
                        key: Key('bind_candidate_${acc.id}'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        leading: CashewAccountIcon(
                          iconKey: acc.iconKey,
                          subType: acc.subType,
                          size: 36,
                        ),
                        title: Text(
                          acc.name,
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                        subtitle: Text(
                          AccountCatalog.findSubType(acc.subType)?.label ??
                              acc.subType,
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                        trailing: Text(
                          CashewMoneyFormat.formatCents(
                            overview.balanceCentByAccountId[acc.id] ??
                                acc.openingBalanceCent,
                          ),
                          style: CashewTypography.billAmount(color: colors.ink),
                        ),
                        onTap: () => Navigator.of(ctx).pop(acc),
                      ),
                  ],
                ),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() => _mutating = true);
    try {
      await widget.controller.bindAccountToLedger(
        ledgerId: widget.ledgerId,
        accountId: picked.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已绑定「${picked.name}」')));
      }
    } on CashewApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.errorResponse?.message ?? '绑定失败，请联网重试')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('绑定失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _confirmUnbind(LocalLedgerBoundAccount bound) async {
    final isOwn = bound.ownerUserId == widget.controller.activeSession?.userId;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: isOwn ? '解绑账户' : '移除成员绑定账户',
      message: '解绑「${bound.name}」后，该账本后续记账与退款将不可再选择此账户；已有历史流水与余额不受影响。',
      confirmLabel: isOwn ? '解绑' : '移除',
      tone: CashewConfirmTone.destructive,
      icon: Icons.link_off_rounded,
    );
    if (!confirmed || !mounted) return;
    setState(() => _mutating = true);
    try {
      await widget.controller.unbindAccountFromLedger(
        ledgerId: widget.ledgerId,
        accountId: bound.accountId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已解绑「${bound.name}」')));
      }
    } on CashewApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.errorResponse?.message ?? '解绑失败，请联网重试')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('解绑失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ledger = _ledger;
        final userId = widget.controller.activeSession?.userId;
        final isOwner = ledger?.role == 'owner';
        final allBound = widget.controller.boundAccountsForLedger(
          widget.ledgerId,
        );
        final myBound = allBound
            .where((b) => b.ownerUserId == userId)
            .toList(growable: false);
        final memberBound = allBound
            .where((b) => b.ownerUserId != userId)
            .toList(growable: false);
        final overview = widget.controller.netWorthOverview;

        return Scaffold(
          backgroundColor: colors.canvas,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: CashewBackTitleRow(
                    backKey: const Key('ledger_bound_accounts_back_btn'),
                    title: '绑定账户',
                    onBack: () => Navigator.of(context).maybePop(),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CashewHeaderIconButton(
                          key: const Key('ledger_bound_accounts_help_btn'),
                          icon: Icons.help_outline_rounded,
                          iconSize: 23,
                          tooltip: '绑定账户说明',
                          onTap: _openHelpSheet,
                        ),
                        const SizedBox(width: 10),
                        CashewHeaderIconButton(
                          key: const Key('ledger_bind_account_btn'),
                          icon: Icons.add_rounded,
                          iconSize: 24,
                          tooltip: '绑定账户',
                          onTap: _mutating ? null : _openBindOwnAccountSheet,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: CashewPullToRefresh(
                    controller: widget.controller,
                    onRefresh: _refresh,
                    child: NotificationListener<ScrollStartNotification>(
                      onNotification: (_) {
                        if (_openAccountId != null) {
                          setState(() => _openAccountId = null);
                        }
                        return false;
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          CashewGlassCard(
                            padding: EdgeInsets.zero,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card - 1,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      16,
                                      16,
                                      8,
                                    ),
                                    child: Text(
                                      '我的绑定账户（${myBound.length}）',
                                      style: CashewTypography.billTitle(
                                        color: colors.ink,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  if (myBound.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        18,
                                      ),
                                      child: Text(
                                        '暂无绑定账户',
                                        style: CashewTypography.caption(
                                          color: colors.ink3,
                                        ),
                                      ),
                                    )
                                  else
                                    for (
                                      var i = 0;
                                      i < myBound.length;
                                      i++
                                    ) ...[
                                      if (i > 0)
                                        Divider(
                                          height: 1,
                                          thickness: 1,
                                          indent: 64,
                                          endIndent: 16,
                                          color: colors.divider,
                                        ),
                                      _BoundAccountRow(
                                        bound: myBound[i],
                                        balanceCent:
                                            overview
                                                .balanceCentByAccountId[myBound[i]
                                                .accountId] ??
                                            myBound[i].currentBalanceCent,
                                        isOwn: true,
                                        canUnbind: !_mutating,
                                        isLast: i == myBound.length - 1,
                                        isOpen:
                                            _openAccountId ==
                                            myBound[i].accountId,
                                        onOpenChanged: (open) => setState(() {
                                          if (open) {
                                            _openAccountId =
                                                myBound[i].accountId;
                                          } else if (_openAccountId ==
                                              myBound[i].accountId) {
                                            _openAccountId = null;
                                          }
                                        }),
                                        onUnbind: () {
                                          setState(() => _openAccountId = null);
                                          _confirmUnbind(myBound[i]);
                                        },
                                      ),
                                    ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          CashewGlassCard(
                            padding: EdgeInsets.zero,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card - 1,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      16,
                                      16,
                                      8,
                                    ),
                                    child: Text(
                                      '成员绑定账户（${memberBound.length}）',
                                      style: CashewTypography.billTitle(
                                        color: colors.ink,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  if (memberBound.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        16,
                                        18,
                                      ),
                                      child: Text(
                                        '暂无成员账户',
                                        style: CashewTypography.caption(
                                          color: colors.ink3,
                                        ),
                                      ),
                                    )
                                  else
                                    for (
                                      var i = 0;
                                      i < memberBound.length;
                                      i++
                                    ) ...[
                                      if (i > 0)
                                        Divider(
                                          height: 1,
                                          thickness: 1,
                                          indent: 64,
                                          endIndent: 16,
                                          color: colors.divider,
                                        ),
                                      _BoundAccountRow(
                                        bound: memberBound[i],
                                        balanceCent:
                                            memberBound[i].currentBalanceCent,
                                        isOwn: false,
                                        canUnbind: isOwner && !_mutating,
                                        isLast: i == memberBound.length - 1,
                                        isOpen:
                                            _openAccountId ==
                                            memberBound[i].accountId,
                                        onOpenChanged: (open) => setState(() {
                                          if (open) {
                                            _openAccountId =
                                                memberBound[i].accountId;
                                          } else if (_openAccountId ==
                                              memberBound[i].accountId) {
                                            _openAccountId = null;
                                          }
                                        }),
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                MemberBoundAccountDetailScreen(
                                                  controller: widget.controller,
                                                  ledgerId: widget.ledgerId,
                                                  boundAccount: memberBound[i],
                                                ),
                                          ),
                                        ),
                                        onUnbind: isOwner
                                            ? () {
                                                setState(
                                                  () => _openAccountId = null,
                                                );
                                                _confirmUnbind(memberBound[i]);
                                              }
                                            : null,
                                      ),
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BoundAccountRow extends StatelessWidget {
  const _BoundAccountRow({
    required this.bound,
    required this.balanceCent,
    required this.isOwn,
    required this.canUnbind,
    required this.isLast,
    required this.isOpen,
    required this.onOpenChanged,
    this.onTap,
    this.onUnbind,
  });

  final LocalLedgerBoundAccount bound;
  final int balanceCent;
  final bool isOwn;
  final bool canUnbind;
  final bool isLast;
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final VoidCallback? onTap;
  final VoidCallback? onUnbind;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final actionBg = isDark ? const Color(0xFFDC2626) : colors.expense;
    final actionLabel = isOwn ? '解绑' : '移除';
    final creditStr = bound.creditLimitCent != null
        ? ' · 额度 ${CashewMoneyFormat.formatCents(bound.creditLimitCent!)}'
        : '';
    final sub = isOwn
        ? '${bound.accountGroup == 'credit' ? '信用账户' : '资金账户'}$creditStr'
        : '${bound.ownerNickname}$creditStr';

    final rowContent = Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('bound_account_row_${bound.accountId}'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, isLast ? 16 : 10),
          child: Row(
            children: [
              CashewAccountIcon(
                iconKey: bound.iconKey,
                subType: bound.subType,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bound.name,
                      style: CashewTypography.billTitle(color: colors.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            sub,
                            style: CashewTypography.caption(
                              color: isOwn ? colors.ink3 : colors.transfer,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isOwn) ...[
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: colors.transfer,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CashewMoneyFormat.formatCents(balanceCent),
                style: CashewTypography.billAmount(color: colors.ink),
              ),
            ],
          ),
        ),
      ),
    );

    if (onUnbind == null) {
      return rowContent;
    }

    return CashewSwipeActionRow(
      actionWidth: 76,
      isOpen: isOpen,
      enabled: canUnbind,
      onOpenChanged: onOpenChanged,
      actions: [
        CashewSwipeAction(
          key: Key('unbind_account_btn_${bound.accountId}'),
          icon: Icons.delete_outline_rounded,
          label: actionLabel,
          backgroundColor: actionBg,
          onTap: canUnbind ? onUnbind : null,
        ),
      ],
      child: rowContent,
    );
  }
}

/// Screen `24B 成员绑定账户 · 只读详情` (`42:12852`).
///
/// Displays another ledger member's bound account in strict read-only mode:
/// - Real server-computed current balance & optional credit limit (not included
///   in the viewer's personal net worth).
/// - Quick "+ 转入资金" CTA (opens transfer pre-targeted to this account).
/// - Transactions within this ledger touching this account.
class MemberBoundAccountDetailScreen extends StatelessWidget {
  const MemberBoundAccountDetailScreen({
    super.key,
    required this.controller,
    required this.ledgerId,
    required this.boundAccount,
  });

  final CashewAppController controller;
  final String ledgerId;
  final LocalLedgerBoundAccount boundAccount;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final latest =
            controller.findBoundAccount(
              boundAccount.accountId,
              ledgerId: ledgerId,
            ) ??
            boundAccount;
        final relatedTxns = controller.allTransactions
            .where(
              (tx) =>
                  tx.deletedAt == null &&
                  tx.ledgerId == ledgerId &&
                  (tx.accountId == latest.accountId ||
                      tx.toAccountId == latest.accountId),
            )
            .toList(growable: false);

        return Scaffold(
          backgroundColor: colors.canvas,
          appBar: AppBar(
            backgroundColor: colors.canvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              '${latest.name} · ${latest.ownerNickname}',
              style: CashewTypography.sectionTitle(color: colors.ink),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.transferSoftBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '仅查看',
                      style: CashewTypography.captionMedium(
                        color: colors.transfer,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: colors.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '账户当前真实余额（不计入我的净资产）',
                      style: CashewTypography.caption(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      CashewMoneyFormat.formatCents(latest.currentBalanceCent),
                      style: CashewTypography.heroBalance(color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '归属成员：${latest.ownerNickname} · ${latest.accountGroup == 'credit' ? '信用账户' : '资金账户'}'
                      '${latest.creditLimitCent != null ? ' · 额度 ${CashewMoneyFormat.formatCents(latest.creditLimitCent!)}' : ''}',
                      style: CashewTypography.captionMedium(
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CashewGlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '不可编辑 / 归档 / 对账 / 支出或转出',
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                    ),
                    if (latest.archivedAt == null)
                      TextButton(
                        key: const Key('member_account_transfer_in_btn'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => RecordTransactionScreen(
                                controller: controller,
                                initialType: 'transfer',
                                initialLedgerId: ledgerId,
                                initialToAccountId: latest.accountId,
                              ),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          backgroundColor: colors.brandSoftBg,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        child: Text(
                          '+ 转入资金',
                          style: CashewTypography.captionMedium(
                            color: colors.brandText,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CashewGlassCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '本账本相关流水（${relatedTxns.length}）',
                      style: CashewTypography.billTitle(color: colors.ink)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    if (relatedTxns.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          '本账本暂无涉及该账户的流水',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      )
                    else
                      for (final tx in relatedTxns)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.note?.isNotEmpty == true
                                          ? tx.note!
                                          : switch (tx.type) {
                                              'transfer' => '跨用户转账',
                                              'refund' => '退款退回',
                                              'income' => '收入',
                                              _ => '支出',
                                            },
                                      style: CashewTypography.billTitle(
                                        color: colors.ink,
                                      ),
                                    ),
                                    Text(
                                      tx.bizDate,
                                      style: CashewTypography.caption(
                                        color: colors.ink3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${tx.type == 'expense' || (tx.type == 'transfer' && tx.accountId == latest.accountId) ? '-' : '+'}${CashewMoneyFormat.formatCents(tx.amountCent)}',
                                style: CashewTypography.billAmount(
                                  color:
                                      tx.type == 'expense' ||
                                          (tx.type == 'transfer' &&
                                              tx.accountId == latest.accountId)
                                      ? colors.expense
                                      : colors.income,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
