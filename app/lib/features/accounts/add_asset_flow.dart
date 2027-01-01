import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/domain/account_catalog.dart';
import '../../core/domain/calculator_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/network/network.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../transactions/record_transaction_screen.dart';

/// Launches the 3-step Add Asset flow (`20` -> optional `21` -> `22`)
/// strictly following Figma `20:3828`, `20:3992`, `20:4081` & `docs/design.md` §15
/// (NO `添加分期` in v1).
Future<void> launchAddAssetFlow(
  BuildContext context, {
  required CashewAppController controller,
}) async {
  final subType = await AddAssetSelectTypeSheet.show(context);
  if (subType == null || !context.mounted) return;

  String iconKey = subType.defaultIconKey;
  if (subType.requiresBankPicker) {
    if (subType.groupKey == AccountCatalog.groupInvestment) {
      final platform = await AddAssetSelectPlatformSheet.show(
        context,
        subType: subType.key,
      );
      if (platform == null || !context.mounted) return;
      iconKey = platform.iconKey;
    } else {
      final bank = await AddAssetSelectBankSheet.show(context);
      if (bank == null || !context.mounted) return;
      iconKey = bank.iconKey;
    }
  }

  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AddEditAccountScreen(
        controller: controller,
        accountGroup: subType.groupKey,
        subType: subType.key,
        initialIconKey: iconKey,
      ),
    ),
  );
}

/// 1:1 Figma restoration of `20 添加资产 · 选择类型` (`20:3828`),
/// strictly omitting v1-excluded `添加分期` per `docs/design.md` §15 & `CODING_STANDARDS.md` §1.2.
class AddAssetSelectTypeSheet extends StatelessWidget {
  const AddAssetSelectTypeSheet({super.key});

  static Future<AccountSubTypeSpec?> show(BuildContext context) {
    return showModalBottomSheet<AccountSubTypeSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => const AddAssetSelectTypeSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('add_asset_select_type_sheet'),
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '选择资产类型',
                    style: CashewTypography.cjk(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: const Key('add_asset_type_close'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                bottomInset > 0 ? bottomInset + 16 : 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final group in AccountCatalog.groups) ...[
                    _TypeGroupCard(
                      title: group.label,
                      items: AccountCatalog.subTypesForGroup(group.key),
                      onSelect: (spec) => Navigator.of(context).pop(spec),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeGroupCard extends StatelessWidget {
  const _TypeGroupCard({
    required this.title,
    required this.items,
    required this.onSelect,
  });

  final String title;
  final List<AccountSubTypeSpec> items;
  final ValueChanged<AccountSubTypeSpec> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(CashewRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: CashewTypography.cjk(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.ink,
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 12,
              crossAxisSpacing: 6,
              mainAxisExtent:
                  44 + 6 + MediaQuery.textScalerOf(context).scale(11) * 1.6,
            ),
            itemBuilder: (context, index) {
              final spec = items[index];
              return InkWell(
                key: Key('asset_type_${spec.key}'),
                onTap: () => onSelect(spec),
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CashewAccountIcon(
                      iconKey: spec.key,
                      subType: spec.key,
                      size: 44,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      spec.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: CashewTypography.cjk(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: colors.ink2,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 1:1 Figma restoration of `21 添加资产 · 选择银行` (`20:3992`).
class AddAssetSelectBankSheet extends StatefulWidget {
  const AddAssetSelectBankSheet({super.key});

  static Future<BankIconSpec?> show(BuildContext context) {
    return showModalBottomSheet<BankIconSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => const AddAssetSelectBankSheet(),
    );
  }

  @override
  State<AddAssetSelectBankSheet> createState() =>
      _AddAssetSelectBankSheetState();
}

class _AddAssetSelectBankSheetState extends State<AddAssetSelectBankSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final banks = AccountCatalog.searchBanks(_query);
    final groupedBanks = [
      for (final category in AccountCatalog.bankCategories)
        (
          category,
          banks
              .where((b) => b.category == category)
              .toList(growable: false),
        ),
    ].where((g) => g.$2.isNotEmpty).toList(growable: false);
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('add_asset_select_bank_sheet'),
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '选择资产图标',
                    style: CashewTypography.cjk(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: const Key('add_asset_bank_close'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 21, color: colors.ink3),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('bank_search_input'),
                      onChanged: (v) => setState(() => _query = v),
                      style: CashewTypography.body(color: colors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '搜索',
                        hintStyle: CashewTypography.body(
                          color: colors.inputPlaceholderOnWhite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: Container(
              margin: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                bottomInset > 0 ? bottomInset + 14 : 20,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(CashewRadius.card),
              ),
              child: groupedBanks.isEmpty
                  ? SizedBox(
                      height: 120,
                      child: Center(
                        child: Text(
                          '未找到相关银行',
                          style: CashewTypography.body(color: colors.ink2),
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 6),
                      children: [
                        for (final group in groupedBanks) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              group.$1,
                              style: CashewTypography.cjk(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: colors.ink3,
                              ),
                            ),
                          ),
                          for (final bank in group.$2)
                            InkWell(
                              key: Key('bank_option_${bank.iconKey}'),
                              onTap: () => Navigator.of(context).pop(bank),
                              child: Container(
                                height: 54,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: colors.divider),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    CashewAccountIcon(
                                      iconKey: bank.iconKey,
                                      subType: 'bank_card',
                                      size: 30,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        bank.label,
                                        style: CashewTypography.detailRow(
                                          color: colors.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 投资理财平台/机构选择列表（按「券商 / 基金平台 / 黄金渠道 / 理财平台」分组）。
class AddAssetSelectPlatformSheet extends StatefulWidget {
  const AddAssetSelectPlatformSheet({super.key, required this.subType});

  final String subType;

  static Future<PlatformIconSpec?> show(
    BuildContext context, {
    required String subType,
  }) {
    return showModalBottomSheet<PlatformIconSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => AddAssetSelectPlatformSheet(subType: subType),
    );
  }

  @override
  State<AddAssetSelectPlatformSheet> createState() =>
      _AddAssetSelectPlatformSheetState();
}

class _AddAssetSelectPlatformSheetState
    extends State<AddAssetSelectPlatformSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final platforms = AccountCatalog.searchPlatforms(widget.subType, _query);
    final grouped = [
      for (final category
          in AccountCatalog.platformCategoriesForSubType(widget.subType))
        (
          category,
          platforms
              .where((p) => p.category == category)
              .toList(growable: false),
        ),
    ].where((g) => g.$2.isNotEmpty).toList(growable: false);
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('add_asset_select_platform_sheet'),
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '选择平台',
                    style: CashewTypography.cjk(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: const Key('add_asset_platform_close'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 21, color: colors.ink3),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('platform_search_input'),
                      onChanged: (v) => setState(() => _query = v),
                      style: CashewTypography.body(color: colors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '搜索',
                        hintStyle: CashewTypography.body(
                          color: colors.inputPlaceholderOnWhite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: Container(
              margin: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                bottomInset > 0 ? bottomInset + 14 : 20,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(CashewRadius.card),
              ),
              child: grouped.isEmpty
                  ? SizedBox(
                      height: 120,
                      child: Center(
                        child: Text(
                          '未找到相关平台',
                          style: CashewTypography.body(color: colors.ink2),
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 6),
                      children: [
                        for (final group in grouped) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              group.$1,
                              style: CashewTypography.cjk(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: colors.ink3,
                              ),
                            ),
                          ),
                          for (final platform in group.$2)
                            InkWell(
                              key: Key('platform_option_${platform.iconKey}'),
                              onTap: () => Navigator.of(context).pop(platform),
                              child: Container(
                                height: 54,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: colors.divider),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    CashewAccountIcon(
                                      iconKey: platform.iconKey,
                                      subType: widget.subType,
                                      size: 30,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        platform.label,
                                        style: CashewTypography.detailRow(
                                          color: colors.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 1:1 Figma restoration of `22 添加资产 · 银行卡` (`20:4081`) and
/// `22A 添加资产 · 信用卡` (`34:6979` / `34:7426`) with `22B 选择出账日期` (`34:7083`)
/// & `22C 设置还款日期` (`34:7255`) when `accountGroup == 'credit'`.
class AddEditAccountScreen extends StatefulWidget {
  const AddEditAccountScreen({
    super.key,
    required this.controller,
    required this.accountGroup,
    required this.subType,
    required this.initialIconKey,
    this.existing,
  });

  final CashewAppController controller;
  final String accountGroup;
  final String subType;
  final String initialIconKey;
  final LocalAccount? existing;

  @override
  State<AddEditAccountScreen> createState() => _AddEditAccountScreenState();
}

class _AddEditAccountScreenState extends State<AddEditAccountScreen> {
  late String _iconKey;
  late bool _includeInNetWorth;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _noteCtrl;

  late int _baseBalanceCent;
  late int _targetBalanceCent;
  late bool _creditIsOverflow;
  bool _recordReconcileTx = false;

  // Credit card optional fields (§5.3, Figma 34:6979 / 34:7083 / 34:7255)
  int? _creditLimitCent;
  int? _statementDay;
  CreditCardDueDayRule? _dueDayRule;
  int? _openingBilledDebtCent;
  late bool _statementDayInPreviousCycle;

  String? _errorText;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  bool get _isArchived => widget.existing?.archivedAt != null;
  bool get _isCredit => widget.accountGroup == AccountCatalog.groupCredit;
  bool get _isInvestment =>
      widget.accountGroup == AccountCatalog.groupInvestment;
  bool get _balanceChanged =>
      _isEdit && !_isArchived && _targetBalanceCent != _baseBalanceCent;
  bool get _hasBookkeepingRecords =>
      _isEdit &&
      widget.controller.hasActiveBookkeepingRecords(widget.existing!.id);

  /// Before any bookkeeping record exists, opening facts are still initialization input.
  bool get _canEditOpeningFacts => !_isEdit || !_hasBookkeepingRecords;
  bool get _isInitializationEdit =>
      _isEdit && !_isArchived && _balanceChanged && !_hasBookkeepingRecords;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _iconKey = e?.iconKey ?? widget.initialIconKey;
    _includeInNetWorth = e?.includeInNetWorth ?? true;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    if (e != null) {
      _baseBalanceCent =
          widget.controller.netWorthOverview.balanceCentByAccountId[e.id] ??
          e.openingBalanceCent;
    } else {
      _baseBalanceCent = 0;
    }
    _targetBalanceCent = _baseBalanceCent;
    _creditIsOverflow = _baseBalanceCent > 0;
    _creditLimitCent = e?.creditLimitCent;
    _statementDay = e?.statementDay;
    _openingBilledDebtCent = e?.openingBilledDebtCent;
    if (e?.dueDayRuleType != null && e?.dueDayRuleValue != null) {
      _dueDayRule = CreditCardDueDayRule(
        ruleType: e!.dueDayRuleType!,
        value: e.dueDayRuleValue!,
      );
    }
    if (e?.statementDayInclusion == 'previous_cycle') {
      _statementDayInPreviousCycle = true;
    } else if (e?.statementDayInclusion == 'next_cycle') {
      _statementDayInPreviousCycle = false;
    } else {
      // Existing credit card with configured cycle & null inclusion defaults to previous_cycle per engine;
      // new credit cards start OFF matching Figma 34:6979.
      _statementDayInPreviousCycle = e != null && e.statementDay != null;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  LocalAccount _currentAccountOrExisting() {
    final e = widget.existing!;
    return widget.controller.accounts.where((a) => a.id == e.id).firstOrNull ??
        e;
  }

  void _refreshBaseBalance() {
    if (!_isEdit) return;
    final e = widget.existing!;
    final latest =
        widget.controller.netWorthOverview.balanceCentByAccountId[e.id] ??
        e.openingBalanceCent;
    _baseBalanceCent = latest;
  }

  String _buildReconcileNote(int beforeCent, int afterCent) {
    if (_isCredit) {
      String label(int c) {
        if (c < 0) return '欠款 ${CashewMoneyFormat.formatCents(-c)}';
        if (c > 0) return '溢缴 ${CashewMoneyFormat.formatCents(c)}';
        return '¥0.00';
      }

      return '平账：${label(beforeCent)} → ${label(afterCent)}';
    }
    return '平账：余额 ${CashewMoneyFormat.formatCents(beforeCent)} → ${CashewMoneyFormat.formatCents(afterCent)}';
  }

  String? _preferredLedgerIdForAccount(String accountId) {
    final selected = widget.controller.selectedLedger;
    if (selected != null &&
        widget.controller
            .boundAccountsForLedger(selected.id)
            .any((b) => b.accountId == accountId)) {
      return selected.id;
    }
    for (final ledger in widget.controller.ledgers) {
      if (ledger.deletedAt != null) continue;
      if (widget.controller
          .boundAccountsForLedger(ledger.id)
          .any((b) => b.accountId == accountId)) {
        return ledger.id;
      }
    }
    return selected?.id;
  }

  bool _hasMetadataChanged(
    LocalAccount e, {
    required int? limitCent,
    required int? stmtDay,
    required CreditCardDueDayRule? dueRule,
    required String? inclusion,
  }) {
    if (_nameCtrl.text.trim() != e.name.trim()) return true;
    if (_iconKey != e.iconKey) return true;
    if (_noteCtrl.text.trim() != (e.note?.trim() ?? '')) return true;
    if (_includeInNetWorth != e.includeInNetWorth) return true;
    if (_isCredit) {
      if (limitCent != e.creditLimitCent) return true;
      if (stmtDay != e.statementDay) return true;
      if (dueRule?.ruleType != e.dueDayRuleType) return true;
      if (dueRule?.value != e.dueDayRuleValue) return true;
      if (inclusion != e.statementDayInclusion) return true;
    }
    return false;
  }

  void _setCreditMode(bool isOverflow) {
    if (_isArchived) return;
    setState(() {
      _creditIsOverflow = isOverflow;
      final abs = _targetBalanceCent.abs();
      _targetBalanceCent = isOverflow ? abs : -abs;
      _errorText = null;
    });
  }

  Future<void> _pickBalance() async {
    if (_isArchived) return;
    final initialCent = _isCredit
        ? _targetBalanceCent.abs()
        : _targetBalanceCent;
    final picked = await _AccountBalanceKeypadSheet.show(
      context,
      isEdit: _isEdit,
      isCredit: _isCredit,
      creditIsOverflow: _creditIsOverflow,
      baseBalanceCent: _baseBalanceCent,
      initialCent: initialCent,
      titleOverride: _isInvestment
          ? (_isEdit ? '修改当前市值' : '设置初始市值')
          : null,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (_isCredit) {
        final abs = picked.abs();
        _targetBalanceCent = abs == 0 ? 0 : (_creditIsOverflow ? abs : -abs);
      } else {
        _targetBalanceCent = picked;
      }
      _errorText = null;
    });
  }

  Future<void> _pickBank() async {
    final sub = AccountCatalog.findSubType(widget.subType);
    if (sub?.requiresBankPicker != true) return;
    if (sub!.groupKey == AccountCatalog.groupInvestment) {
      final platform = await AddAssetSelectPlatformSheet.show(
        context,
        subType: widget.subType,
      );
      if (platform != null && mounted) {
        setState(() => _iconKey = platform.iconKey);
      }
      return;
    }
    final bank = await AddAssetSelectBankSheet.show(context);
    if (bank != null && mounted) {
      setState(() => _iconKey = bank.iconKey);
    }
  }

  Future<void> _pickAvailableCredit() async {
    if (_isArchived || _creditLimitCent == null) return;
    final currentAvail = _creditLimitCent! + _targetBalanceCent;
    final picked = await _AccountBalanceKeypadSheet.show(
      context,
      isEdit: _isEdit,
      isCredit: true,
      creditIsOverflow: false,
      baseBalanceCent: currentAvail,
      initialCent: currentAvail < 0 ? 0 : currentAvail,
      titleOverride: '输入可用额度',
      baseLabelOverride: '当前可用：${CashewMoneyFormat.formatCents(currentAvail)}',
    );
    if (picked == null || !mounted) return;
    final nextBalance = picked - _creditLimitCent!;
    setState(() {
      _targetBalanceCent = nextBalance;
      _creditIsOverflow = nextBalance > 0;
      _errorText = null;
    });
  }

  Future<void> _showCreditBalanceHelp() {
    return showCashewHelpSheet(
      context: context,
      title: '信用卡余额说明',
      confirmKey: const Key('credit_balance_help_ok'),
      items: const [
        CashewHelpItem(
          icon: Icons.calculate_rounded,
          title: '可用额度反算',
          description: '填写总额度后，输入银行显示的可用额度，系统会自动推算当前欠款或溢缴款。',
        ),
        CashewHelpItem(
          icon: Icons.sync_alt_rounded,
          title: '记录平账记录',
          description: '关闭开关直接调整余额，不计入收支统计；开启后将跳转记一笔记录差额。',
        ),
      ],
    );
  }

  /// A confirmed billed debt larger than the current opening debt is no longer valid: drop it so
  /// the account falls back to `pending_split` instead of failing validation on save.
  int? _effectiveBilledCent(int openingCent) {
    final billed = _openingBilledDebtCent;
    if (billed == null) return null;
    final maxDebt = openingCent < 0 ? -openingCent : 0;
    return billed <= maxDebt ? billed : null;
  }

  Future<void> _pickCreditLimit() async {
    final res = await _CreditLimitSheet.show(
      context,
      initialCent: _creditLimitCent,
    );
    if (res == null || !mounted) return;
    setState(() {
      _creditLimitCent = res.value;
      _errorText = null;
    });
  }

  Future<void> _pickOpeningBilledDebt() async {
    if (_isArchived) return;
    final res = await _CreditLimitSheet.show(
      context,
      initialCent: _openingBilledDebtCent,
      title: '设置本期已出账欠款',
      errorText: '请输入有效的已出账欠款（0 至 999,999,999.99）',
      sheetKey: 'credit_billed_debt_sheet',
      inputKey: 'credit_billed_debt_input',
      confirmKey: 'credit_billed_debt_confirm_button',
    );
    if (res == null || !mounted) return;
    setState(() {
      _openingBilledDebtCent = res.value;
      _errorText = null;
    });
  }

  Future<void> _pickStatementDay() async {
    final res = await CreditStatementDaySheet.show(
      context,
      selectedDay: _statementDay,
    );
    if (res == null || !mounted) return;
    setState(() {
      _statementDay = res.value;
      _errorText = null;
    });
  }

  Future<void> _pickDueDay() async {
    final res = await CreditDueDaySheet.show(context, initialRule: _dueDayRule);
    if (res == null || !mounted) return;
    setState(() {
      _dueDayRule = res.value;
      _errorText = null;
    });
  }

  Future<void> _showStatementInclusionHelp() {
    return showCashewHelpSheet(
      context: context,
      title: '出账日账单归属说明',
      confirmKey: const Key('statement_inclusion_help_ok'),
      items: const [
        CashewHelpItem(
          icon: Icons.event_available_rounded,
          title: '开启',
          description: '出账日当天的消费、还款、退款及对账调整将计入上一期（当前出账）账单。',
        ),
        CashewHelpItem(
          icon: Icons.event_repeat_rounded,
          title: '关闭',
          description: '出账日当天的流水将计入下一期账单。',
        ),
      ],
    );
  }

  String _formatDueDayLabel() {
    final rule = _dueDayRule;
    if (rule == null) return '请选择';
    if (rule.ruleType == 'days_after_statement') {
      return '出账日后${rule.value}天';
    }
    return '每月${rule.value}日';
  }

  Future<void> _save() async {
    int? limitCent;
    int? stmtDay;
    CreditCardDueDayRule? dueRule;
    String? inclusion;

    if (_isCredit) {
      limitCent = _creditLimitCent;
      stmtDay = _statementDay;
      dueRule = _dueDayRule;

      if (stmtDay != null && dueRule == null) {
        setState(() => _errorText = '请同时设置还款日');
        return;
      }
      if (stmtDay == null && dueRule != null) {
        setState(() => _errorText = '请同时设置出账日');
        return;
      }
      if (stmtDay != null && dueRule != null) {
        inclusion = _statementDayInPreviousCycle
            ? 'previous_cycle'
            : 'next_cycle';
      }
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    try {
      if (!_isEdit) {
        await widget.controller.createAccountOffline(
          accountGroup: widget.accountGroup,
          subType: widget.subType,
          iconKey: _iconKey,
          name: _nameCtrl.text,
          note: _noteCtrl.text,
          includeInNetWorth: _includeInNetWorth,
          openingBalanceCent: _targetBalanceCent,
          creditLimitCent: limitCent,
          statementDay: stmtDay,
          dueDayRule: dueRule,
          statementDayInclusion: inclusion,
          openingBilledDebtCent: _isCredit ? _openingBilledDebtCent : null,
        );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }

      final fresh = _currentAccountOrExisting();
      final metadataChanged = _hasMetadataChanged(
        fresh,
        limitCent: limitCent,
        stmtDay: stmtDay,
        dueRule: dueRule,
        inclusion: inclusion,
      );

      if (_isInitializationEdit) {
        // No bookkeeping records yet: changing the balance is still account initialization (§5.3),
        // so update the opening facts offline instead of creating an adjustment or transaction.
        final openingCent = _targetBalanceCent;
        await widget.controller.updateAccountOffline(
          accountId: fresh.id,
          name: _nameCtrl.text,
          iconKey: _iconKey,
          note: _noteCtrl.text,
          includeInNetWorth: _includeInNetWorth,
          openingBalanceCent: openingCent,
          openingEffectiveDate:
              openingCent == 0 ? null : fresh.openingEffectiveDate,
          sort: fresh.sort,
          creditLimitCent: _isCredit ? limitCent : null,
          statementDay: _isCredit ? stmtDay : null,
          dueDayRule: _isCredit ? dueRule : null,
          statementDayInclusion: _isCredit ? inclusion : null,
          openingBilledDebtCent: _isCredit
              ? _effectiveBilledCent(openingCent)
              : null,
          updateOpeningSplit: _isCredit,
          initializationOnly: true,
        );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }

      if (_balanceChanged && !_recordReconcileTx) {
        if (_isInvestment) {
          // Investment accounts use offline market-value re-estimation (§5.8).
          await widget.controller.createAccountValuation(
            accountId: fresh.id,
            targetBalanceCent: _targetBalanceCent,
            effectiveDate: widget.controller.todayBizDate,
            reason: _buildReconcileNote(
              _baseBalanceCent,
              _targetBalanceCent,
            ),
          );
        } else {
          // Run online target-balance reconciliation FIRST before putting any
          // metadata mutation for this account into the local outbox (§8.2).
          await widget.controller.createAccountAdjustment(
            accountId: fresh.id,
            targetBalanceCent: _targetBalanceCent,
            effectiveDate: widget.controller.todayBizDate,
            reason: _buildReconcileNote(_baseBalanceCent, _targetBalanceCent),
          );
        }
        if (metadataChanged) {
          final afterAdj = _currentAccountOrExisting();
          await widget.controller.updateAccountOffline(
            accountId: afterAdj.id,
            name: _nameCtrl.text,
            iconKey: _iconKey,
            note: _noteCtrl.text,
            includeInNetWorth: _includeInNetWorth,
            openingBalanceCent: afterAdj.openingBalanceCent,
            openingEffectiveDate: afterAdj.openingEffectiveDate,
            sort: afterAdj.sort,
            creditLimitCent: _isCredit ? limitCent : null,
            statementDay: _isCredit ? stmtDay : null,
            dueDayRule: _isCredit ? dueRule : null,
            statementDayInclusion: _isCredit ? inclusion : null,
          );
        }
        if (mounted) Navigator.of(context).pop(true);
        return;
      }

      if (_balanceChanged && _recordReconcileTx) {
        final beforeCent = _baseBalanceCent;
        final afterCent = _targetBalanceCent;
        final deltaCent = afterCent - beforeCent;
        if (metadataChanged) {
          await widget.controller.updateAccountOffline(
            accountId: fresh.id,
            name: _nameCtrl.text,
            iconKey: _iconKey,
            note: _noteCtrl.text,
            includeInNetWorth: _includeInNetWorth,
            openingBalanceCent: fresh.openingBalanceCent,
            openingEffectiveDate: fresh.openingEffectiveDate,
            sort: fresh.sort,
            creditLimitCent: _isCredit ? limitCent : null,
            statementDay: _isCredit ? stmtDay : null,
            dueDayRule: _isCredit ? dueRule : null,
            statementDayInclusion: _isCredit ? inclusion : null,
          );
        }
        if (!mounted) return;
        setState(() => _saving = false);
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => RecordTransactionScreen(
              controller: widget.controller,
              initialType: deltaCent < 0 ? 'expense' : 'income',
              initialLedgerId: _preferredLedgerIdForAccount(fresh.id),
              initialAccountId: fresh.id,
              initialAmountCent: deltaCent.abs(),
              initialNote: _buildReconcileNote(beforeCent, afterCent),
            ),
          ),
        );
        if (!mounted) return;
        if (saved == true) {
          Navigator.of(context).pop(true);
        } else {
          setState(_refreshBaseBalance);
        }
        return;
      }

      // Metadata-only edit (or archived account): pure offline save.
      await widget.controller.updateAccountOffline(
        accountId: fresh.id,
        name: _nameCtrl.text,
        iconKey: _iconKey,
        note: _noteCtrl.text,
        includeInNetWorth: _includeInNetWorth,
        openingBalanceCent: fresh.openingBalanceCent,
        openingEffectiveDate: fresh.openingEffectiveDate,
        sort: fresh.sort,
        creditLimitCent: _isCredit ? limitCent : null,
        statementDay: _isCredit ? stmtDay : null,
        dueDayRule: _isCredit ? dueRule : null,
        statementDayInclusion: _isCredit ? inclusion : null,
        openingBilledDebtCent: _isCredit
            ? _effectiveBilledCent(fresh.openingBalanceCent)
            : null,
        updateOpeningSplit: _isCredit && _canEditOpeningFacts,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AccountStorageException catch (ex) {
      if (mounted) {
        setState(() {
          if (ex.errorCode == 'ACCOUNT_BALANCE_VERSION_MISMATCH') {
            _refreshBaseBalance();
          }
          _errorText = ex.message;
        });
      }
    } on CashewApiException catch (ex) {
      if (mounted) {
        setState(() => _errorText = ex.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  BoxDecoration _cardDecoration(CashewColors colors, bool isDark) {
    return BoxDecoration(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(CashewRadius.card),
      border: isDark ? Border.all(color: colors.borderHairline) : null,
      boxShadow: [
        BoxShadow(
          color: colors.shadowAmbient,
          offset: const Offset(0, 3),
          blurRadius: 12,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subLabel = AccountCatalog.findSubType(widget.subType)?.label ?? '账户';
    final iconLabel = AccountCatalog.iconDisplayLabel(_iconKey, widget.subType);
    final canPickBank =
        AccountCatalog.findSubType(widget.subType)?.requiresBankPicker ?? false;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Nav Header: < 添加资产-银行卡 / < 添加资产-信用卡
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: CashewBackTitleRow(
                  backKey: const Key('account_form_back_btn'),
                  title: _isEdit ? '编辑资产-$subLabel' : '添加资产-$subLabel',
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: _isCredit
                      ? CashewHeaderIconButton(
                          key: const Key('credit_balance_help_btn'),
                          icon: Icons.help_outline_rounded,
                          iconSize: 21,
                          tooltip: '说明',
                          onTap: _showCreditBalanceHelp,
                        )
                      : null,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    // Card 1: 账户类型 / 名称 / 备注
                    Container(
                      decoration: _cardDecoration(colors, isDark),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          InkWell(
                            onTap: canPickBank ? _pickBank : null,
                            child: SizedBox(
                              height: 58,
                              child: Row(
                                children: [
                                  Text(
                                    '账户类型',
                                    style: CashewTypography.detailRow(
                                      color: colors.ink,
                                    ),
                                  ),
                                  const Spacer(),
                                  CashewAccountIcon(
                                    iconKey: _iconKey,
                                    subType: widget.subType,
                                    size: 26,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    iconLabel,
                                    style: CashewTypography.detailRow(
                                      color: colors.brandText,
                                    ),
                                  ),
                                  if (canPickBank) ...[
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 16,
                                      color: colors.brandText,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          Container(height: 1, color: colors.divider),
                          SizedBox(
                            height: 54,
                            child: Row(
                              children: [
                                Text(
                                  '名称',
                                  style: CashewTypography.detailRow(
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TextField(
                                    key: const Key('account_form_name_input'),
                                    controller: _nameCtrl,
                                    textAlign: TextAlign.right,
                                    style: CashewTypography.detailRow(
                                      color: colors.ink,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      border: InputBorder.none,
                                      hintText: '点此输入...',
                                      hintStyle: CashewTypography.detailRow(
                                        color: colors.inputPlaceholderOnWhite,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(height: 1, color: colors.divider),
                          SizedBox(
                            height: 52,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: TextField(
                                key: const Key('account_form_note_input'),
                                controller: _noteCtrl,
                                style: CashewTypography.body(color: colors.ink),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: '备注（可不填）',
                                  hintStyle: CashewTypography.body(
                                    color: colors.inputPlaceholderOnWhite,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (_isCredit) ...[
                      // Card 2 (Credit): 总额度 / 当前欠款 (Figma 34:6979)
                      Container(
                        decoration: _cardDecoration(colors, isDark),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            InkWell(
                              key: const Key('credit_limit_row'),
                              onTap: _pickCreditLimit,
                              child: SizedBox(
                                height: 54,
                                child: Row(
                                  children: [
                                    Text(
                                      '总额度',
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _creditLimitCent == null
                                          ? '未设置'
                                          : CashewMoneyFormat.formatCents(
                                              _creditLimitCent!,
                                              includeCurrencySymbol: false,
                                            ),
                                      key: const Key('credit_limit_value'),
                                      style: _creditLimitCent == null
                                          ? CashewTypography.detailRow(
                                              color: colors
                                                  .inputPlaceholderOnWhite,
                                            )
                                          : CashewTypography.numeric(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                              color: colors.ink,
                                            ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: colors.ink3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_creditLimitCent != null) ...[
                              Container(height: 1, color: colors.divider),
                              InkWell(
                                key: const Key('credit_available_row'),
                                onTap: _isArchived
                                    ? null
                                    : _pickAvailableCredit,
                                child: SizedBox(
                                  height: 54,
                                  child: Row(
                                    children: [
                                      Text(
                                        '可用额度',
                                        style: CashewTypography.detailRow(
                                          color: colors.ink,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        CashewMoneyFormat.formatCents(
                                          _creditLimitCent! +
                                              _targetBalanceCent,
                                        ),
                                        key: const Key(
                                          'credit_available_value',
                                        ),
                                        style: CashewTypography.numeric(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                          color: _isArchived
                                              ? colors.ink2
                                              : colors.brandText,
                                        ),
                                      ),
                                      if (!_isArchived) ...[
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: colors.ink3,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            Container(height: 1, color: colors.divider),
                            InkWell(
                              key: const Key('account_form_balance_input'),
                              onTap: _isArchived ? null : _pickBalance,
                              child: SizedBox(
                                height: 58,
                                child: Row(
                                  children: [
                                    Text(
                                      '当前余额',
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    _CreditBalanceModeToggle(
                                      isOverflow: _creditIsOverflow,
                                      enabled: !_isArchived,
                                      onChanged: _setCreditMode,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            CashewMoneyFormat.formatCents(
                                              _targetBalanceCent.abs(),
                                            ),
                                            key: const Key(
                                              'account_form_balance_value',
                                            ),
                                            maxLines: 1,
                                            style: CashewTypography.numeric(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: colors.ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!_isArchived) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: colors.ink3,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (_canEditOpeningFacts) ...[
                              Container(height: 1, color: colors.divider),
                              InkWell(
                                key: const Key('credit_billed_debt_row'),
                                onTap: _isArchived
                                    ? null
                                    : _pickOpeningBilledDebt,
                                child: SizedBox(
                                  height: 54,
                                  child: Row(
                                    children: [
                                      Text(
                                        '本期已出账欠款',
                                        style: CashewTypography.detailRow(
                                          color: colors.ink,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        _openingBilledDebtCent == null
                                            ? '待确认'
                                            : CashewMoneyFormat.formatCents(
                                                _openingBilledDebtCent!,
                                              ),
                                        key: const Key(
                                          'credit_billed_debt_value',
                                        ),
                                        style: CashewTypography.numeric(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                          color: _openingBilledDebtCent == null
                                              ? colors.inputPlaceholderOnWhite
                                              : colors.ink,
                                        ),
                                      ),
                                      if (!_isArchived) ...[
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: colors.ink3,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (_balanceChanged && !_isInitializationEdit) ...[
                              Container(height: 1, color: colors.divider),
                              _ReconcileToggleRow(
                                deltaCent:
                                    _targetBalanceCent - _baseBalanceCent,
                                value: _recordReconcileTx,
                                onChanged: (v) =>
                                    setState(() => _recordReconcileTx = v),
                              ),
                            ],
                            if (_isInitializationEdit) ...[
                              Container(height: 1, color: colors.divider),
                              const _InitializationHintRow(),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Card 3 (Credit): 出账日 / 还款日 / 出账日账单算在上一期 (Figma 34:6979)
                      Container(
                        decoration: _cardDecoration(colors, isDark),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            InkWell(
                              key: const Key('credit_statement_day_row'),
                              onTap: _pickStatementDay,
                              child: SizedBox(
                                height: 54,
                                child: Row(
                                  children: [
                                    Text(
                                      '出账日',
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _statementDay == null
                                          ? '请选择'
                                          : '每月$_statementDay日',
                                      key: const Key(
                                        'credit_statement_day_value',
                                      ),
                                      style: CashewTypography.detailRow(
                                        color: _statementDay == null
                                            ? colors.inputPlaceholderOnWhite
                                            : colors.brandText,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: _statementDay == null
                                          ? colors.ink3
                                          : colors.brandText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Container(height: 1, color: colors.divider),
                            InkWell(
                              key: const Key('credit_due_day_row'),
                              onTap: _pickDueDay,
                              child: SizedBox(
                                height: 54,
                                child: Row(
                                  children: [
                                    Text(
                                      '还款日',
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _formatDueDayLabel(),
                                      key: const Key('credit_due_day_value'),
                                      style: CashewTypography.detailRow(
                                        color: _dueDayRule == null
                                            ? colors.inputPlaceholderOnWhite
                                            : colors.brandText,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: _dueDayRule == null
                                          ? colors.ink3
                                          : colors.brandText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Container(height: 1, color: colors.divider),
                            SizedBox(
                              height: 58,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '出账日账单算在上一期',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: CashewTypography.detailRow(
                                              color: colors.ink,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        InkWell(
                                          key: const Key(
                                            'statement_inclusion_help_btn',
                                          ),
                                          onTap: _showStatementInclusionHelp,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(2),
                                            child: Icon(
                                              Icons.help_outline_rounded,
                                              size: 21,
                                              color: colors.ink3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Switch(
                                    key: const Key(
                                      'credit_statement_inclusion_switch',
                                    ),
                                    value: _statementDayInPreviousCycle,
                                    onChanged: (v) => setState(
                                      () => _statementDayInPreviousCycle = v,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      // Card 2 (Fund): 当前余额 / 账户余额 (Figma 20:4081 / 22B)
                      Container(
                        decoration: _cardDecoration(colors, isDark),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            InkWell(
                              key: const Key('account_form_balance_input'),
                              onTap: _isArchived ? null : _pickBalance,
                              child: SizedBox(
                                height: 56,
                                child: Row(
                                  children: [
                                    Text(
                                      _isInvestment
                                          ? (_isEdit ? '当前市值' : '初始市值')
                                          : (_isEdit ? '当前余额' : '账户余额'),
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            CashewMoneyFormat.formatCents(
                                              _targetBalanceCent,
                                            ),
                                            key: const Key(
                                              'account_form_balance_value',
                                            ),
                                            maxLines: 1,
                                            style: CashewTypography.numeric(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: colors.ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!_isArchived) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: colors.ink3,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (_balanceChanged && !_isInitializationEdit) ...[
                              Container(height: 1, color: colors.divider),
                              if (_isInvestment)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    '差额 ${CashewMoneyFormat.formatCents(_targetBalanceCent - _baseBalanceCent, showPlusSign: true)} · 将记一笔市值重估（可离线，不计入收支）',
                                    key: const Key('account_form_valuation_hint'),
                                    style: CashewTypography.caption(
                                      color: colors.ink3,
                                    ),
                                  ),
                                )
                              else
                                _ReconcileToggleRow(
                                  deltaCent:
                                      _targetBalanceCent - _baseBalanceCent,
                                  value: _recordReconcileTx,
                                  onChanged: (v) =>
                                      setState(() => _recordReconcileTx = v),
                                ),
                            ],
                            if (_isInitializationEdit) ...[
                              Container(height: 1, color: colors.divider),
                              const _InitializationHintRow(),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Card 4: 是否计入总资产 (币种 strictly removed per v1 spec)
                    Container(
                      decoration: _cardDecoration(colors, isDark),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '是否计入总资产',
                                  style: CashewTypography.detailRow(
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '开启后，账户余额将计入总资产',
                                  style: CashewTypography.caption(
                                    color: colors.ink3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            key: const Key(
                              'account_form_include_net_worth_switch',
                            ),
                            value: _includeInNetWorth,
                            onChanged: (v) =>
                                setState(() => _includeInNetWorth = v),
                          ),
                        ],
                      ),
                    ),

                    if (_errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorText!,
                        key: const Key('account_form_error'),
                        style: CashewTypography.captionMedium(
                          color: colors.expense,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    CashewPrimaryButton(
                      key: const Key('account_form_save_button'),
                      label: '保存',
                      fullWidth: true,
                      borderRadius: 14,
                      minHeight: 48,
                      isLoading: _saving,
                      onPressed: _save,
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
}

/// Sentinel wrapper to distinguish "dismissed without change" (`null`) from
/// "explicitly cleared to null" (`CreditPickerChoice(null)`).
class CreditPickerChoice<T> {
  const CreditPickerChoice(this.value);
  final T? value;
}

class _CreditBalanceModeToggle extends StatelessWidget {
  const _CreditBalanceModeToggle({
    required this.isOverflow,
    required this.enabled,
    required this.onChanged,
  });

  final bool isOverflow;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;

    Widget pill({
      required Key key,
      required String label,
      required bool active,
      required Color activeColor,
      required VoidCallback onTap,
    }) {
      return GestureDetector(
        key: key,
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active ? colors.surfaceCard : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: CashewTypography.cjk(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: active ? activeColor : colors.ink2,
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1.0 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: colors.segmentedTrack,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            pill(
              key: const Key('credit_mode_debt'),
              label: '欠款',
              active: !isOverflow,
              activeColor: colors.expense,
              onTap: () => onChanged(false),
            ),
            pill(
              key: const Key('credit_mode_overflow'),
              label: '溢缴',
              active: isOverflow,
              activeColor: colors.income,
              onTap: () => onChanged(true),
            ),
          ],
        ),
      ),
    );
  }
}

class _InitializationHintRow extends StatelessWidget {
  const _InitializationHintRow();

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '尚未产生记账，修改将直接更新账户期初金额',
              key: const Key('account_form_initialization_hint'),
              style: CashewTypography.caption(color: colors.ink3),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReconcileToggleRow extends StatelessWidget {
  const _ReconcileToggleRow({
    required this.deltaCent,
    required this.value,
    required this.onChanged,
  });

  final int deltaCent;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDecrease = deltaCent < 0;
    final deltaText = CashewMoneyFormat.formatCents(
      deltaCent,
      showPlusSign: true,
    );
    final actionText = isDecrease ? '将记支出' : '将记收入';

    return Padding(
      key: const Key('account_form_reconcile_row'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '记录平账记录',
                  style: CashewTypography.detailRow(color: colors.ink),
                ),
                const SizedBox(height: 3),
                Text(
                  '差额 $deltaText · $actionText',
                  key: const Key('account_form_reconcile_delta'),
                  style: CashewTypography.caption(
                    color: isDecrease ? colors.expense : colors.income,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('account_form_reconcile_switch'),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _AccountBalanceKeypadSheet extends StatefulWidget {
  const _AccountBalanceKeypadSheet({
    required this.isEdit,
    required this.isCredit,
    required this.creditIsOverflow,
    required this.baseBalanceCent,
    required this.initialCent,
    this.titleOverride,
    this.baseLabelOverride,
  });

  final bool isEdit;
  final bool isCredit;
  final bool creditIsOverflow;
  final int baseBalanceCent;
  final int initialCent;
  final String? titleOverride;
  final String? baseLabelOverride;

  static Future<int?> show(
    BuildContext context, {
    required bool isEdit,
    required bool isCredit,
    required bool creditIsOverflow,
    required int baseBalanceCent,
    required int initialCent,
    String? titleOverride,
    String? baseLabelOverride,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _AccountBalanceKeypadSheet(
        isEdit: isEdit,
        isCredit: isCredit,
        creditIsOverflow: creditIsOverflow,
        baseBalanceCent: baseBalanceCent,
        initialCent: initialCent,
        titleOverride: titleOverride,
        baseLabelOverride: baseLabelOverride,
      ),
    );
  }

  @override
  State<_AccountBalanceKeypadSheet> createState() =>
      _AccountBalanceKeypadSheetState();
}

class _AccountBalanceKeypadSheetState
    extends State<_AccountBalanceKeypadSheet> {
  late final CalculatorEngine _engine;
  String? _error;

  @override
  void initState() {
    super.initState();
    _engine = CalculatorEngine(
      allowZero: true,
      allowNegative: !widget.isCredit,
    );
    _engine.setFromCents(widget.initialCent);
  }

  void _onKey(String key) {
    setState(() {
      _engine.pressKey(key);
      _error = null;
    });
  }

  void _onSecondary() {
    setState(() {
      if (widget.isCredit) {
        _engine.clear();
      } else {
        _engine.toggleSign();
      }
      _error = null;
    });
  }

  void _onConfirm() {
    if (_engine.hasPendingExpression) {
      final eval = _engine.evaluateInPlace();
      setState(() {
        _error = eval.isValid ? null : _mapError(eval.error);
      });
      return;
    }
    final eval = _engine.evaluateForSave();
    if (!eval.isValid) {
      setState(() => _error = _mapError(eval.error));
      return;
    }
    Navigator.of(context).pop(eval.amountCent!);
  }

  String _mapError(CalculatorError? err) => switch (err) {
    CalculatorError.amountOverflow => '金额超出上限（999,999,999.99）',
    CalculatorError.invalidExpression => '表达式无效，请重新输入',
    CalculatorError.amountMustBePositive || null => '请输入有效金额',
  };

  String _formattedCurrentBase() {
    if (widget.isCredit) {
      if (widget.baseBalanceCent < 0) {
        return '欠款 ${CashewMoneyFormat.formatCents(-widget.baseBalanceCent)}';
      }
      if (widget.baseBalanceCent > 0) {
        return '溢缴 ${CashewMoneyFormat.formatCents(widget.baseBalanceCent)}';
      }
      return '¥0.00';
    }
    return CashewMoneyFormat.formatCents(widget.baseBalanceCent);
  }

  String _displayValueText() {
    final raw = _engine.displayText;
    if (raw == '-' || raw == CalculatorEngine.minusSymbol) {
      return '-¥0';
    }
    if (raw.startsWith('-') || raw.startsWith(CalculatorEngine.minusSymbol)) {
      return '-¥${raw.substring(1)}';
    }
    return '¥$raw';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final title =
        widget.titleOverride ??
        (widget.isEdit
            ? '修改当前余额'
            : (widget.isCredit
                  ? (widget.creditIsOverflow ? '设置溢缴金额' : '设置当前欠款')
                  : '设置账户余额'));

    return Container(
      key: const Key('account_balance_keypad_sheet'),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: CashewTypography.drawerTitle(color: colors.ink),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: const Key('balance_keypad_close_btn'),
                  backgroundColor: colors.segmentedTrack,
                  elevated: false,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.segmentedTrack,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  if (widget.baseLabelOverride != null)
                    Flexible(
                      child: Text(
                        widget.baseLabelOverride!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                    )
                  else if (widget.isEdit)
                    Flexible(
                      child: Text(
                        '当前余额：${_formattedCurrentBase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                    )
                  else if (widget.isCredit)
                    Text(
                      widget.creditIsOverflow ? '溢缴' : '欠款',
                      style: CashewTypography.captionMedium(
                        color: widget.creditIsOverflow
                            ? colors.income
                            : colors.expense,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _displayValueText(),
                          key: const Key('balance_keypad_display'),
                          maxLines: 1,
                          style: CashewTypography.numeric(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                _error!,
                key: const Key('balance_keypad_error'),
                style: CashewTypography.captionMedium(color: colors.expense),
              ),
            ),
          CashewQianjiKeypad(
            docked: true,
            saveLabel: '确定',
            saveKey: const Key('balance_keypad_confirm_btn'),
            secondaryLabel: widget.isCredit ? '清零' : '±',
            secondaryKey: const Key('balance_keypad_secondary_btn'),
            onSecondaryTap: _onSecondary,
            hasPendingExpression: _engine.hasPendingExpression,
            onKeyTap: _onKey,
            onSave: _onConfirm,
          ),
        ],
      ),
    );
  }
}

/// Credit-card amount sheet (总额度 / 本期已出账欠款) backed by the app's own
/// `QianjiKeypad` instead of a system text keyboard.
class _CreditLimitSheet extends StatefulWidget {
  const _CreditLimitSheet({
    this.initialCent,
    this.title = '设置总额度',
    this.errorText = '请输入有效的授信额度（0 至 999,999,999.99）',
    this.sheetKey = 'credit_limit_sheet',
    this.inputKey = 'credit_limit_input',
    this.confirmKey = 'credit_limit_confirm_button',
  });

  final int? initialCent;
  final String title;
  final String errorText;
  final String sheetKey;
  final String inputKey;
  final String confirmKey;

  static Future<CreditPickerChoice<int>?> show(
    BuildContext context, {
    int? initialCent,
    String title = '设置总额度',
    String errorText = '请输入有效的授信额度（0 至 999,999,999.99）',
    String sheetKey = 'credit_limit_sheet',
    String inputKey = 'credit_limit_input',
    String confirmKey = 'credit_limit_confirm_button',
  }) {
    return showModalBottomSheet<CreditPickerChoice<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _CreditLimitSheet(
        initialCent: initialCent,
        title: title,
        errorText: errorText,
        sheetKey: sheetKey,
        inputKey: inputKey,
        confirmKey: confirmKey,
      ),
    );
  }

  @override
  State<_CreditLimitSheet> createState() => _CreditLimitSheetState();
}

class _CreditLimitSheetState extends State<_CreditLimitSheet> {
  late int? _creditLimitCent = widget.initialCent;
  String? _error;

  Future<void> _pickAmount() async {
    final picked = await CashewAmountKeypadSheet.show(
      context,
      title: '输入授信额度',
      initialCent: _creditLimitCent,
      allowZero: true,
      allowClear: true,
      clearLabel: '清除',
      sheetKey: const Key('credit_limit_keypad_sheet'),
      confirmKey: const Key('credit_limit_keypad_confirm_btn'),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _creditLimitCent = picked.cents;
      _error = null;
    });
  }

  void _confirm() {
    final cents = _creditLimitCent;
    if (cents == null) {
      Navigator.of(context).pop(const CreditPickerChoice<int>(null));
      return;
    }
    if (cents < 0 || cents > CashewMoneyFormat.maxSingleAmountCent) {
      setState(() => _error = widget.errorText);
      return;
    }
    Navigator.of(context).pop(CreditPickerChoice<int>(cents));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;

    return Container(
      key: Key(widget.sheetKey),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: CashewTypography.drawerTitle(color: colors.ink),
                  ),
                ),
                if (widget.initialCent != null)
                  TextButton(
                    key: const Key('credit_limit_clear_button'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(const CreditPickerChoice<int>(null)),
                    child: const Text('清除'),
                  ),
                CashewHeaderIconButton.close(
                  key: const Key('credit_limit_close_button'),
                  backgroundColor: colors.surfaceSubtle,
                  elevated: false,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          InkWell(
              key: Key(widget.inputKey),
              borderRadius: BorderRadius.circular(14),
              onTap: _pickAmount,
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: colors.inputFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _error != null
                        ? colors.expense
                        : colors.borderSubtle,
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '¥',
                      style: CashewTypography.numeric(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.ink2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _creditLimitCent == null
                            ? '点击使用自定义键盘输入'
                            : CashewMoneyFormat.formatCents(
                                _creditLimitCent!,
                                includeCurrencySymbol: false,
                              ),
                        style: _creditLimitCent == null
                            ? CashewTypography.numeric(
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                color: colors.inputPlaceholderOnWhite,
                              )
                            : CashewTypography.numeric(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: colors.ink,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('credit_keypad_error'),
                style: CashewTypography.captionMedium(color: colors.expense),
              ),
            ],
            const SizedBox(height: 16),
            CashewPrimaryButton(
              key: Key(widget.confirmKey),
              label: '确定',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 46,
              onPressed: _confirm,
            ),
          ],
        ),
    );
  }
}

/// 1:1 Figma restoration of `22B 添加资产 · 选择出账日期` (`34:7083`).
class CreditStatementDaySheet extends StatelessWidget {
  const CreditStatementDaySheet({super.key, this.selectedDay});

  final int? selectedDay;

  static Future<CreditPickerChoice<int>?> show(
    BuildContext context, {
    int? selectedDay,
  }) {
    return showModalBottomSheet<CreditPickerChoice<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => CreditStatementDaySheet(selectedDay: selectedDay),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('credit_statement_day_sheet'),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        bottomInset > 0 ? bottomInset + 12 : 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 28,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '选择出账日期',
                  style: CashewTypography.cjk(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.ink,
                  ),
                ),
                if (selectedDay != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      key: const Key('statement_day_clear_button'),
                      onTap: () =>
                          Navigator.of(context)
                              .pop(const CreditPickerChoice<int>(null)),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          '清除',
                          style: CashewTypography.cjk(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: colors.brandText,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _DayNumberGrid(
            maxDay: 31,
            selectedDay: selectedDay,
            keyPrefix: 'statement_day_cell',
            onSelect: (day) =>
                Navigator.of(context).pop(CreditPickerChoice<int>(day)),
          ),
          if (bottomInset <= 0) ...[
            const SizedBox(height: 14),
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
        ],
      ),
    );
  }
}

/// 1:1 Figma restoration of `22C 添加资产 · 设置还款日期` (`34:7255`).
class CreditDueDaySheet extends StatefulWidget {
  const CreditDueDaySheet({super.key, this.initialRule});

  final CreditCardDueDayRule? initialRule;

  static Future<CreditPickerChoice<CreditCardDueDayRule>?> show(
    BuildContext context, {
    CreditCardDueDayRule? initialRule,
  }) {
    return showModalBottomSheet<CreditPickerChoice<CreditCardDueDayRule>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => CreditDueDaySheet(initialRule: initialRule),
    );
  }

  @override
  State<CreditDueDaySheet> createState() => _CreditDueDaySheetState();
}

class _CreditDueDaySheetState extends State<CreditDueDaySheet> {
  late String _ruleType;

  @override
  void initState() {
    super.initState();
    _ruleType = widget.initialRule?.ruleType ?? 'fixed_day';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final maxDay = _ruleType == 'days_after_statement' ? 28 : 31;
    final highlightedDay = widget.initialRule?.ruleType == _ruleType
        ? widget.initialRule?.value
        : null;

    return Container(
      key: const Key('credit_due_day_sheet'),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        bottomInset > 0 ? bottomInset + 12 : 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 28,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '请设置还款日期',
                  style: CashewTypography.cjk(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.ink,
                  ),
                ),
                if (widget.initialRule != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      key: const Key('due_day_clear_button'),
                      onTap: () => Navigator.of(context).pop(
                        const CreditPickerChoice<CreditCardDueDayRule>(null),
                      ),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          '清除',
                          style: CashewTypography.cjk(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: colors.brandText,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Segmented toggle: 固定还款日 | 出账日后N天 (Figma 34:7255)
          Container(
            width: 280,
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: colors.segmentedTrack,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _DueRuleSegmentTab(
                    key: const Key('due_rule_tab_fixed_day'),
                    label: '固定还款日',
                    selected: _ruleType == 'fixed_day',
                    isDark: isDark,
                    onTap: () => setState(() => _ruleType = 'fixed_day'),
                  ),
                ),
                Expanded(
                  child: _DueRuleSegmentTab(
                    key: const Key('due_rule_tab_days_after'),
                    label: '出账日后N天',
                    selected: _ruleType == 'days_after_statement',
                    isDark: isDark,
                    onTap: () =>
                        setState(() => _ruleType = 'days_after_statement'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // Constant 5-row height so toggling 固定还款日 (1-31) vs 出账日后N天 (1-28) never jumps
          _DayNumberGrid(
            maxDay: maxDay,
            selectedDay: highlightedDay,
            keyPrefix: 'due_day_cell',
            onSelect: (day) => Navigator.of(context).pop(
              CreditPickerChoice<CreditCardDueDayRule>(
                CreditCardDueDayRule(ruleType: _ruleType, value: day),
              ),
            ),
          ),
          if (bottomInset <= 0) ...[
            const SizedBox(height: 14),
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
        ],
      ),
    );
  }
}

class _DueRuleSegmentTab extends StatelessWidget {
  const _DueRuleSegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? colors.brandSoftBg : colors.surfaceCard)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected && !isDark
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
            color: selected
                ? (isDark ? colors.brandText : colors.ink)
                : colors.ink2,
          ),
        ),
      ),
    );
  }
}

class _DayNumberGrid extends StatelessWidget {
  const _DayNumberGrid({
    required this.maxDay,
    required this.selectedDay,
    required this.keyPrefix,
    required this.onSelect,
  });

  final int maxDay;
  final int? selectedDay;
  final String keyPrefix;
  final ValueChanged<int> onSelect;

  static const double _rowHeight = 48;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return SizedBox(
      height: _rowHeight * 5,
      child: GridView.builder(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: maxDay,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
          mainAxisExtent: _rowHeight,
        ),
        itemBuilder: (context, index) {
          final day = index + 1;
          final active = day == selectedDay;
          return InkWell(
            key: Key('${keyPrefix}_$day'),
            onTap: () => onSelect(day),
            borderRadius: BorderRadius.circular(20),
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: active
                    ? BoxDecoration(
                        gradient: colors.primaryGradient,
                        shape: BoxShape.circle,
                      )
                    : null,
                child: Text(
                  '$day',
                  style: CashewTypography.numeric(
                    fontSize: 15,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? Colors.white : colors.ink,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
