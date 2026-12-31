import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';

/// Pickers opened from the `记一笔` meta pills (`3:414` QianjiKeypadDock).
///
/// The record screens (`3:275` / `3:721`) have no dedicated picker frames, so
/// each sheet reuses the matching drawer of `cashew原型图` in single-select form:
/// - account → `16 筛选 · 关联资产` (`15:3025` AssetDrawer)
/// - ledger  → `18 搜索 · 选择账本` (`15:3207` LedgerDrawer)
/// - time    → `19 筛选 · 选择日期` (`15:3277` DateWheelDrawer), extended with
///   hour/minute wheels because a bill carries `biz_time`.

/// Unchecked checkbox stroke (Light `#CBD5E1` from Figma `15:3052`).
Color _mutedStroke(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? context.cashewColors.borderSubtle
    : const Color(0xFFCBD5E1);

/// Primary pill & checked box fill: Figma `#0066F0` (Light) and WCAG AA
/// `#1D4ED8` (`brandGradientStart`) in Dark so white text/icon stays >= 4.5:1.
Color _primaryFill(BuildContext context) {
  final colors = context.cashewColors;
  return Theme.of(context).brightness == Brightness.dark
      ? colors.brandGradientStart
      : colors.brandText;
}

/// `Btn_确定` / `Btn_取消` pill: 62×32, radius 16, 13px label.
class _SheetPill extends StatelessWidget {
  const _SheetPill({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Material(
      color: primary ? _primaryFill(context) : colors.surfaceCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minWidth: 62, minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          child: Text(
            label,
            style: CashewTypography.cjk(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: primary ? Colors.white : colors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// 20×20 radius-5 checkbox (`15:3040` checked / `15:3052` unchecked).
class _SelectionCheck extends StatelessWidget {
  const _SelectionCheck({required this.checked, this.round = false});

  final bool checked;
  final bool round;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: checked ? _primaryFill(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(round ? 10 : 5),
        border: checked
            ? null
            : Border.all(color: _mutedStroke(context), width: 1.5),
      ),
      child: checked
          ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
          : null,
    );
  }
}

/// White list card inside the drawer (radius 20, 16px horizontal padding,
/// 14px gap above and below each 1px hairline divider matching `15:3030`/`15:3215`).
class _SheetCard extends StatelessWidget {
  const _SheetCard({
    required this.children,
    this.verticalPadding = 12,
    this.compact = false,
    this.scrollable = true,
  });

  final bool compact;
  final bool scrollable;

  final List<Widget> children;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: compact ? 13 : 29,
            thickness: 1,
            color: colors.divider,
          ),
        );
      }
      rows.add(children[i]);
    }
    final card = Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: scrollable
          ? SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: verticalPadding,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: rows),
            )
          : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: verticalPadding,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: rows),
            ),
    );
    if (!scrollable) return card;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: compact ? 396 : MediaQuery.sizeOf(context).height * 0.62,
      ),
      child: card,
    );
  }
}

// ---------------------------------------------------------------------------
// Account picker — `16 筛选 · 关联资产` (`15:3025`)
// ---------------------------------------------------------------------------

class RecordAccountPickerSheet extends StatefulWidget {
  const RecordAccountPickerSheet({
    super.key,
    required this.controller,
    required this.accounts,
    required this.title,
    this.memberAccounts = const [],
    this.initialAccountId,
    this.compact = false,
    this.emptyMessage,
    this.emptyActionLabel,
    this.onEmptyAction,
  });
  final bool compact;
  final CashewAppController controller;
  final List<LocalAccount> accounts;
  final List<LocalLedgerBoundAccount> memberAccounts;
  final String title;
  final String? initialAccountId;
  final String? emptyMessage;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;

  static Future<String?> show(
    BuildContext context, {
    required CashewAppController controller,
    required List<LocalAccount> accounts,
    List<LocalLedgerBoundAccount> memberAccounts = const [],
    required String title,
    String? initialAccountId,
    bool compact = false,
    String? emptyMessage,
    String? emptyActionLabel,
    VoidCallback? onEmptyAction,
  }) => showCashewBottomSheet<String>(
    context: context,
    builder: (_) => RecordAccountPickerSheet(
      controller: controller,
      accounts: accounts,
      memberAccounts: memberAccounts,
      title: title,
      initialAccountId: initialAccountId,
      compact: compact,
      emptyMessage: emptyMessage,
      emptyActionLabel: emptyActionLabel,
      onEmptyAction: onEmptyAction,
    ),
  );

  @override
  State<RecordAccountPickerSheet> createState() =>
      _RecordAccountPickerSheetState();
}

class _RecordAccountPickerSheetState extends State<RecordAccountPickerSheet> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    final hasOwn = widget.accounts.any((a) => a.id == widget.initialAccountId);
    final hasMember = widget.memberAccounts.any(
      (b) => b.accountId == widget.initialAccountId,
    );
    _selected = (hasOwn || hasMember) ? widget.initialAccountId : null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final overview = widget.controller.netWorthOverview;
    final metrics = widget.controller.creditCardMetricsById;
    final isEmpty = widget.accounts.isEmpty && widget.memberAccounts.isEmpty;

    return CashewBottomSheetShell(
      key: const Key('record_account_sheet'),
      title: widget.title,
      showHandle: !widget.compact,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.compact) ...[
            _SheetPill(label: '取消', onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: 8),
          ],
          _SheetPill(
            key: const Key('record_account_confirm_btn'),
            label: '确定',
            onTap: () {
              if (_selected != null || !widget.compact) {
                Navigator.of(context).pop(_selected);
              }
            },
          ),
        ],
      ),
      child: isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.emptyMessage ?? '当前账本暂无绑定账户，请先前往账本绑定账户',
                    textAlign: TextAlign.center,
                    style: CashewTypography.body(color: colors.ink3),
                  ),
                  if (widget.onEmptyAction != null) ...[
                    const SizedBox(height: 14),
                    CashewPrimaryButton(
                      key: const Key('picker_goto_bind_accounts_btn'),
                      label: widget.emptyActionLabel ?? '去绑定账户',
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onEmptyAction!();
                      },
                    ),
                  ],
                ],
              ),
            )
          : SingleChildScrollView(
              key: const Key('record_account_list_scroll'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.accounts.isNotEmpty) ...[
                    if (widget.memberAccounts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 6),
                        child: Text(
                          '我的账户',
                          style: CashewTypography.captionMedium(
                            color: colors.ink2,
                          ),
                        ),
                      ),
                    _SheetCard(
                      compact: widget.compact,
                      scrollable: false,
                      children: [
                        for (final acc in widget.accounts)
                          _buildRow(
                            context,
                            acc,
                            balanceCent:
                                overview.balanceCentByAccountId[acc.id] ??
                                acc.openingBalanceCent,
                            availableCent: metrics[acc.id]?.availableCreditCent,
                          ),
                      ],
                    ),
                  ],
                  if (widget.memberAccounts.isNotEmpty) ...[
                    if (widget.accounts.isNotEmpty) const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: Text(
                        '成员账户（仅可转入）',
                        style: CashewTypography.captionMedium(
                          color: colors.transfer,
                        ),
                      ),
                    ),
                    _SheetCard(
                      compact: widget.compact,
                      scrollable: false,
                      children: [
                        for (final member in widget.memberAccounts)
                          _buildMemberRow(context, member),
                      ],
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildMemberRow(BuildContext context, LocalLedgerBoundAccount member) {
    final colors = context.cashewColors;
    final checked = member.accountId == _selected;
    final sub = member.creditLimitCent != null
        ? '成员：${member.ownerNickname} · 额度 ${CashewMoneyFormat.formatCents(member.creditLimitCent!)}'
        : '成员：${member.ownerNickname} · 仅查看/转入';
    return InkWell(
      key: Key('pick_account_${member.accountId}'),
      onTap: () => setState(() => _selected = member.accountId),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            CashewAccountIcon(
              iconKey: member.iconKey,
              subType: member.subType,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.cjk(
                      fontSize: 11,
                      color: colors.ink3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.4,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  CashewMoneyFormat.formatCents(member.currentBalanceCent),
                  style: CashewTypography.numeric(
                    fontSize: 14,
                    color: colors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            _SelectionCheck(checked: checked, round: widget.compact),
          ],
        ),
      ),
    );
  }

  String _accountSubtitle(LocalAccount acc, int? availableCent) {
    if (availableCent != null) {
      return '可用:${CashewMoneyFormat.formatCents(availableCent)}';
    }
    if (acc.note != null && acc.note!.trim().isNotEmpty) {
      return acc.note!.trim();
    }
    return switch (acc.subType) {
      'bank_card' => '储蓄卡',
      'wechat' => '零钱',
      'alipay' => '余额',
      _ =>
        AccountCatalog.findSubType(acc.subType)?.label ??
            AccountCatalog.iconDisplayLabel(acc.iconKey, acc.subType),
    };
  }

  Widget _buildRow(
    BuildContext context,
    LocalAccount acc, {
    required int balanceCent,
    int? availableCent,
  }) {
    final colors = context.cashewColors;
    final checked = acc.id == _selected;
    final sub = _accountSubtitle(acc, availableCent);
    return InkWell(
      key: Key('pick_account_${acc.id}'),
      onTap: () => setState(() => _selected = acc.id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            CashewAccountIcon(
              iconKey: acc.iconKey,
              subType: acc.subType,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    acc.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.cjk(
                      fontSize: 11,
                      color: colors.ink3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.4,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  CashewMoneyFormat.formatCents(balanceCent),
                  style: CashewTypography.numeric(
                    fontSize: 14,
                    color: colors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            _SelectionCheck(checked: checked, round: widget.compact),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ledger picker — `18 搜索 · 选择账本` (`15:3207`)
// ---------------------------------------------------------------------------

/// Result of [RecordLedgerPickerSheet]: `ledgerId == null` means 不挂靠账本.
typedef RecordLedgerPick = ({String? ledgerId});

class RecordLedgerPickerSheet extends StatefulWidget {
  const RecordLedgerPickerSheet({
    super.key,
    required this.controller,
    required this.allowUnlinked,
    this.initialLedgerId,
  });

  final CashewAppController controller;

  /// Transfers may stay outside any ledger (`docs/design.md` §4.1).
  final bool allowUnlinked;
  final String? initialLedgerId;

  static Future<RecordLedgerPick?> show(
    BuildContext context, {
    required CashewAppController controller,
    required bool allowUnlinked,
    String? initialLedgerId,
  }) {
    return showCashewBottomSheet<RecordLedgerPick>(
      context: context,
      builder: (_) => RecordLedgerPickerSheet(
        controller: controller,
        allowUnlinked: allowUnlinked,
        initialLedgerId: initialLedgerId,
      ),
    );
  }

  @override
  State<RecordLedgerPickerSheet> createState() =>
      _RecordLedgerPickerSheetState();
}

class _RecordLedgerPickerSheetState extends State<RecordLedgerPickerSheet> {
  /// Figma swatches `15:3218` / `15:3228` / `15:3237` (@85%).
  static const _swatches = [
    Color(0xD90066F0),
    Color(0xD90EA5E9),
    Color(0xD910B981),
  ];

  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialLedgerId;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final visible = widget.controller.visibleLedgers;
    final ledgers = <LocalLedger>[...visible];
    // Preserve an existing hidden ledger when editing a historical bill.
    if (widget.initialLedgerId != null &&
        !ledgers.any((l) => l.id == widget.initialLedgerId)) {
      final hidden = widget.controller.ledgers
          .where((l) => l.id == widget.initialLedgerId)
          .firstOrNull;
      if (hidden != null) ledgers.add(hidden);
    }
    final countByLedger = <String, int>{};
    for (final tx in widget.controller.allTransactions) {
      if (tx.deletedAt == null && tx.ledgerId != null) {
        countByLedger[tx.ledgerId!] = (countByLedger[tx.ledgerId!] ?? 0) + 1;
      }
    }

    return CashewBottomSheetShell(
      key: const Key('record_ledger_sheet'),
      title: '选择账本',
      showHandle: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SheetPill(label: '取消', onTap: () => Navigator.pop(context)),
          const SizedBox(width: 8),
          _SheetPill(
            key: const Key('record_ledger_confirm_btn'),
            label: '确定',
            primary: true,
            onTap: () {
              if (_selected != null || widget.allowUnlinked) {
                Navigator.of(context).pop((ledgerId: _selected));
              }
            },
          ),
        ],
      ),
      child: _SheetCard(
        verticalPadding: 14,
        children: [
          for (var i = 0; i < ledgers.length; i++)
            _buildRow(
              context,
              key: Key('pick_ledger_${ledgers[i].id}'),
              swatch: Container(
                width: 54,
                height: 36,
                decoration: BoxDecoration(
                  color: _swatches[i % _swatches.length],
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              name: ledgers[i].name,
              tag: ledgers[i].isInitial
                  ? '初始账本'
                  : (ledgers[i].hiddenAt != null
                        ? '已隐藏 · 共 ${countByLedger[ledgers[i].id] ?? 0} 笔'
                        : '共 ${countByLedger[ledgers[i].id] ?? 0} 笔'),
              checked: _selected == ledgers[i].id,
              onTap: () => setState(() => _selected = ledgers[i].id),
            ),
          if (widget.allowUnlinked)
            _buildRow(
              context,
              key: const Key('pick_ledger_none'),
              swatch: Container(
                width: 54,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.transferSoftBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: colors.transfer,
                ),
              ),
              name: '不挂靠账本',
              tag: '仅个人记录',
              checked: _selected == null,
              onTap: () => setState(() => _selected = null),
            ),
        ],
      ),
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required Key key,
    required Widget swatch,
    required String name,
    required String tag,
    required bool checked,
    required VoidCallback onTap,
  }) {
    final colors = context.cashewColors;
    return InkWell(
      key: key,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            swatch,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.cjk(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.incomeSoftBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: CashewTypography.cjk(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: colors.income,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _SelectionCheck(checked: checked, round: true),
          ],
        ),
      ),
    );
  }
}

/// Single selection for the recurring category and frequency drawers (29D/E).
Future<String?> showRecordChoiceSheet(
  BuildContext context, {
  required String title,
  required Map<String, String> options,
  required String? selected,
  required String keyPrefix,
  bool showInitials = false,
}) {
  String? draft = options.containsKey(selected) ? selected : null;
  return showCashewBottomSheet<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final colors = context.cashewColors;
        return CashewBottomSheetShell(
          title: title,
          showHandle: false,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetPill(label: '取消', onTap: () => Navigator.pop(context)),
              const SizedBox(width: 8),
              _SheetPill(
                key: Key('${keyPrefix}_confirm'),
                label: '确定',
                primary: true,
                onTap: () => Navigator.pop(context, draft),
              ),
            ],
          ),
          child: options.isEmpty
              ? const Text('暂无可选项')
              : _SheetCard(
                  compact: true,
                  children: [
                    for (final option in options.entries)
                      InkWell(
                        key: Key('${keyPrefix}_${option.key}'),
                        onTap: () => update(() => draft = option.key),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 46),
                          child: Row(
                            children: [
                              if (showInitials && option.value.isNotEmpty) ...[
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: colors.surfaceMuted,
                                  child: Text(
                                    option.value.characters.first,
                                    style: CashewTypography.captionMedium(
                                      color: colors.ink2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Text(
                                  option.value,
                                  style: CashewTypography.billTitle(
                                    color: colors.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              _SelectionCheck(
                                checked: draft == option.key,
                                round: true,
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
  );
}
