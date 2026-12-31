import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_catalog.dart';
import '../../core/domain/bill_search_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/ledger_bound_accounts_screen.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../transactions/bill_detail_sheet.dart';
import '../transactions/bill_home_tab.dart';

/// 1:1 Figma restoration of all 7 Search & Filter screens:
/// - `10 账单搜索` (`10:1917`)
/// - `14 搜索 · 时间筛选` (`15:2938`)
/// - `15 搜索 · 筛选` (`15:2976`)
/// - `16 筛选 · 关联资产` (`15:3023`)
/// - `17 筛选 · 分类` (`15:3097` — income/expense two-level only per `docs/design.md` §11)
/// - `18 搜索 · 选择账本` (`15:3205` — incl. 全选 / 已隐藏 / 个人记录)
/// - `19 筛选 · 选择日期` (`15:3275`)
class BillSearchScreen extends StatefulWidget {
  const BillSearchScreen({
    super.key,
    required this.controller,
    this.initialCategoryId,
    this.initialLedgerId,
    this.initialIncludePersonal,
  });

  final CashewAppController controller;
  final String? initialCategoryId;
  final String? initialLedgerId;
  final bool? initialIncludePersonal;

  @override
  State<BillSearchScreen> createState() => _BillSearchScreenState();
}

enum _SearchOverlay { none, time, filter }

class _BillSearchScreenState extends State<BillSearchScreen> {
  final TextEditingController _keywordCtrl = TextEditingController();
  final TextEditingController _minAmtCtrl = TextEditingController();
  final TextEditingController _maxAmtCtrl = TextEditingController();

  late BillSearchFilter _filter;
  _SearchOverlay _overlay = _SearchOverlay.none;

  // Draft fields inside open overlays
  SearchTimePreset _draftTimePreset = SearchTimePreset.all;
  String? _draftCustomStart;
  String? _draftCustomEnd;
  Set<String> _draftAccountIds = {};
  Set<String> _draftCategoryIds = {};
  SearchBillType _draftBillType = SearchBillType.all;

  int? _cachedSearchRev;
  BillSearchFilter? _cachedSearchFilter;
  String? _cachedSearchToday;
  List<SearchMonthGroup> _cachedGroups = const [];
  List<_SearchFlatRow> _cachedFlatRows = const [];

  List<LocalCategory> _categoriesInScope(Set<String> ledgerIds) {
    final all = widget.controller.allCategories;
    if (ledgerIds.isEmpty) return all;
    return all
        .where((c) => ledgerIds.contains(c.ledgerId))
        .toList(growable: false);
  }

  List<_SearchFlatRow> _computeFlatRows(CashewAppController ctrl) {
    final rev = ctrl.dataRevision;
    final today = ctrl.todayBizDate;
    if (_cachedSearchRev == rev &&
        identical(_cachedSearchFilter, _filter) &&
        _cachedSearchToday == today) {
      return _cachedFlatRows;
    }
    final groups = BillSearchEngine.search(
      allTransactions: ctrl.allTransactions,
      allCategories: ctrl.allCategories,
      filter: _filter,
      todayBizDate: today,
    );
    final rows = <_SearchFlatRow>[];
    for (var gi = 0; gi < groups.length; gi++) {
      final g = groups[gi];
      rows.add(_SearchMonthHeaderRow(group: g, isFirstGroup: gi == 0));
      for (var ti = 0; ti < g.transactions.length; ti++) {
        rows.add(
          _SearchTxItemRow(
            tx: g.transactions[ti],
            isFirstInGroup: ti == 0,
            isLastInGroup: ti == g.transactions.length - 1,
          ),
        );
      }
    }
    _cachedSearchRev = rev;
    _cachedSearchFilter = _filter;
    _cachedSearchToday = today;
    _cachedGroups = groups;
    _cachedFlatRows = rows;
    return rows;
  }

  @override
  void initState() {
    super.initState();
    final isPersonalOnlyInit =
        widget.initialIncludePersonal == true && widget.initialLedgerId == null;
    final initialLedger = isPersonalOnlyInit
        ? null
        : (widget.initialLedgerId ?? widget.controller.selectedLedger?.id);
    final initCats = widget.initialCategoryId != null
        ? {widget.initialCategoryId!}
        : const <String>{};
    _draftCategoryIds = {...initCats};
    _filter = BillSearchFilter(
      ledgerIds: initialLedger != null ? {initialLedger} : const {},
      includePersonalRecords:
          widget.initialIncludePersonal ?? (initialLedger == null),
      categoryIds: initCats,
    );
  }

  @override
  void dispose() {
    _keywordCtrl.dispose();
    _minAmtCtrl.dispose();
    _maxAmtCtrl.dispose();
    super.dispose();
  }

  String _timeBarLabel() {
    if (_filter.timePreset == SearchTimePreset.custom &&
        (_filter.customStartDate != null || _filter.customEndDate != null)) {
      return '自定义';
    }
    return _filter.timePreset.label;
  }

  String _ledgerBarLabel() {
    final visibleCount = widget.controller.visibleLedgers.length;
    if (_filter.ledgerIds.isEmpty && !_filter.includePersonalRecords) {
      return '未选账本';
    }
    if (_filter.ledgerIds.isEmpty && _filter.includePersonalRecords) {
      return '个人记录';
    }
    if (_filter.ledgerIds.length == 1 && !_filter.includePersonalRecords) {
      final id = _filter.ledgerIds.first;
      for (final l in widget.controller.ledgers) {
        if (l.id == id) return l.name;
      }
    }
    if (_filter.ledgerIds.length >= visibleCount && visibleCount > 0) {
      return '全部账本';
    }
    return '已选${_filter.ledgerIds.length + (_filter.includePersonalRecords ? 1 : 0)}项';
  }

  void _toggleTimeOverlay() {
    setState(() {
      if (_overlay == _SearchOverlay.time) {
        _overlay = _SearchOverlay.none;
      } else {
        _draftTimePreset = _filter.timePreset;
        _draftCustomStart = _filter.customStartDate;
        _draftCustomEnd = _filter.customEndDate;
        _overlay = _SearchOverlay.time;
      }
    });
  }

  void _toggleFilterOverlay() {
    setState(() {
      if (_overlay == _SearchOverlay.filter) {
        _overlay = _SearchOverlay.none;
      } else {
        _draftAccountIds = {..._filter.accountIds};
        _draftCategoryIds = {..._filter.categoryIds};
        _draftBillType = _filter.billType;
        _minAmtCtrl.text = _filter.minAmountCent != null
            ? CashewMoneyFormat.formatCents(
                _filter.minAmountCent!,
                includeCurrencySymbol: false,
                useGrouping: false,
              )
            : '';
        _maxAmtCtrl.text = _filter.maxAmountCent != null
            ? CashewMoneyFormat.formatCents(
                _filter.maxAmountCent!,
                includeCurrencySymbol: false,
                useGrouping: false,
              )
            : '';
        _overlay = _SearchOverlay.filter;
      }
    });
  }

  static int? _parseOptionalCents(String raw) {
    final t = raw.trim().replaceAll(',', '');
    if (t.isEmpty) return null;
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    if (y == null) return null;
    final f = int.parse((m.group(2) ?? '').padRight(2, '0'));
    return y * 100 + f;
  }

  Future<void> _openWheelDatePicker({required bool isStart}) async {
    final current = isStart ? _draftCustomStart : _draftCustomEnd;
    final picked = await CashewWheelDatePickerSheet.show(
      context,
      initialIso: current ?? widget.controller.todayBizDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _draftTimePreset = SearchTimePreset.custom;
        if (isStart) {
          _draftCustomStart = picked;
        } else {
          _draftCustomEnd = picked;
        }
      });
    }
  }

  List<LocalAccount> _accountsInScope(Set<String> ledgers, bool personal) {
    final ctrl = widget.controller;
    if (personal) return ctrl.accounts;
    final bound = {
      for (final id in ledgers)
        for (final a in ctrl.boundAccountsForLedger(id, activeOnly: true))
          a.accountId,
    };
    return ctrl.accounts
        .where((a) => a.archivedAt == null && bound.contains(a.id))
        .toList();
  }

  Future<void> _openAssetPicker() async {
    final picked = await _FilterAssetSheet.show(
      context,
      controller: widget.controller,
      accounts: _accountsInScope(
        _filter.ledgerIds,
        _filter.includePersonalRecords,
      ),
      ledgerIds: _filter.ledgerIds,
      initialSelected: _draftAccountIds,
    );
    if (picked != null && mounted) {
      setState(() => _draftAccountIds = picked);
    }
  }

  Future<void> _openCategoryPicker() async {
    final picked = await _FilterCategorySheet.show(
      context,
      categories: _categoriesInScope(_filter.ledgerIds),
      initialSelected: _draftCategoryIds,
    );
    if (picked != null && mounted) {
      setState(() => _draftCategoryIds = picked);
    }
  }

  Future<void> _openLedgerPicker() async {
    setState(() => _overlay = _SearchOverlay.none);
    final res = await _SearchLedgerSheet.show(
      context,
      controller: widget.controller,
      initialLedgerIds: _filter.ledgerIds,
      initialIncludePersonal: _filter.includePersonalRecords,
    );
    if (res != null && mounted) {
      setState(() {
        final availableAccounts = _accountsInScope(
          res.ledgerIds,
          res.includePersonal,
        ).map((a) => a.id).toSet();
        final availableCategories = _categoriesInScope(
          res.ledgerIds,
        ).map((c) => c.id).toSet();
        _filter = _filter.copyWith(
          accountIds: _filter.accountIds.intersection(availableAccounts),
          categoryIds: _filter.categoryIds.intersection(availableCategories),
          ledgerIds: res.ledgerIds,
          includePersonalRecords: res.includePersonal,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) {
            final flatRows = _computeFlatRows(ctrl);
            final groups = _cachedGroups;
            final catById = {for (final c in ctrl.allCategories) c.id: c};
            final accById = {for (final a in ctrl.accounts) a.id: a};
            final txById = {for (final t in ctrl.allTransactions) t.id: t};
            final refundedByOriginalId = {
              for (final entry in ctrl.refundStatsByOriginalId.entries)
                entry.key: entry.value.refundedCent,
            };

            return Column(
              children: [
                // Unified top block (status bar + `< 搜索账单` + filter bar)
                Container(
                  color: colors.surfaceCard,
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header: < 搜索账单
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                          child: CashewBackTitleRow(
                            backKey: const Key('search_back_btn'),
                            title: '搜索账单',
                            backBackgroundColor: colors.surfaceSubtle,
                            backElevated: false,
                            onBack: () => Navigator.of(context).maybePop(),
                          ),
                        ),

                        // 3-Column Filter Bar (`全部 ▾` | `筛选 ▾` | `日常账本 ▾`)
                        SizedBox(
                          height: 44,
                          child: Row(
                            children: [
                              Expanded(
                                child: _FilterBarTab(
                                  key: const Key('search_tab_time'),
                                  label: _timeBarLabel(),
                                  active:
                                      _overlay == _SearchOverlay.time ||
                                      _filter.timePreset !=
                                          SearchTimePreset.all,
                                  expanded: _overlay == _SearchOverlay.time,
                                  onTap: _toggleTimeOverlay,
                                ),
                              ),
                              Expanded(
                                child: _FilterBarTab(
                                  key: const Key('search_tab_filter'),
                                  label: '筛选',
                                  active:
                                      _overlay == _SearchOverlay.filter ||
                                      _filter.hasAdvancedFilter,
                                  expanded: _overlay == _SearchOverlay.filter,
                                  onTap: _toggleFilterOverlay,
                                ),
                              ),
                              Expanded(
                                child: _FilterBarTab(
                                  key: const Key('search_tab_ledger'),
                                  label: _ledgerBarLabel(),
                                  active: false,
                                  expanded: false,
                                  onTap: _openLedgerPicker,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Body + Dropdown Overlay Stack
                Expanded(
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: Stack(
                      children: [
                        Column(
                          children: [
                            // Keyword Search Bar
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                10,
                              ),
                              child: Container(
                                height: 42,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceCard,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: colors.borderHairline,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.search_rounded,
                                      size: 21,
                                      color: colors.ink3,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        key: const Key('search_keyword_input'),
                                        controller: _keywordCtrl,
                                        onChanged: (v) => setState(() {
                                          _filter = _filter.copyWith(
                                            keyword: v,
                                          );
                                        }),
                                        style: CashewTypography.body(
                                          color: colors.ink,
                                        ),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          border: InputBorder.none,
                                          hintText: '搜索：分类、备注、金额',
                                          hintStyle: CashewTypography.body(
                                            color:
                                                colors.inputPlaceholderOnWhite,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_keywordCtrl.text.isNotEmpty)
                                      InkWell(
                                        onTap: () {
                                          _keywordCtrl.clear();
                                          setState(() {
                                            _filter = _filter.copyWith(
                                              keyword: '',
                                            );
                                          });
                                        },
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 22,
                                          color: colors.ink3,
                                        ),
                                      )
                                    else
                                      InkWell(
                                        onTap: _toggleFilterOverlay,
                                        child: Icon(
                                          Icons.filter_list_rounded,
                                          size: 22,
                                          color: colors.ink3,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),

                            // Results List grouped by YYYY/MM
                            Expanded(
                              child: CashewPullToRefresh(
                                controller: ctrl,
                                child: groups.isEmpty
                                    ? LayoutBuilder(
                                        builder: (context, constraints) =>
                                            SingleChildScrollView(
                                              physics:
                                                  const AlwaysScrollableScrollPhysics(),
                                              child: ConstrainedBox(
                                                constraints: BoxConstraints(
                                                  minHeight:
                                                      constraints.maxHeight,
                                                ),
                                                child: Center(
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .search_off_rounded,
                                                        size: 42,
                                                        color: colors.ink3,
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      Text(
                                                        '没有符合条件的账单',
                                                        key: const Key(
                                                          'search_empty_text',
                                                        ),
                                                        style:
                                                            CashewTypography.body(
                                                              color:
                                                                  colors.ink3,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                      )
                                    : ListView.builder(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          2,
                                          16,
                                          28,
                                        ),
                                        itemCount: flatRows.length,
                                        itemBuilder: (context, index) {
                                          final row = flatRows[index];
                                          if (row is _SearchMonthHeaderRow) {
                                            return _SearchMonthHeaderSlice(
                                              group: row.group,
                                              topSpacing: row.isFirstGroup
                                                  ? 0
                                                  : 12,
                                            );
                                          }
                                          final item = row as _SearchTxItemRow;
                                          return _SearchTxSlice(
                                            tx: item.tx,
                                            isFirstInGroup: item.isFirstInGroup,
                                            isLastInGroup: item.isLastInGroup,
                                            catById: catById,
                                            accById: accById,
                                            resolveAccountName:
                                                ctrl.displayAccountName,
                                            txById: txById,
                                            refundedCent:
                                                refundedByOriginalId[item
                                                    .tx
                                                    .id] ??
                                                0,
                                            onTap: () => BillDetailSheet.show(
                                              context,
                                              controller: ctrl,
                                              transaction: item.tx,
                                            ),
                                          );
                                        },
                                      ),
                              ),
                            ),
                          ],
                        ),

                        // Scrim + Overlay Panel (`14 时间筛选` or `15 筛选`)
                        if (_overlay != _SearchOverlay.none) ...[
                          Positioned.fill(
                            child: GestureDetector(
                              onTap: () => setState(
                                () => _overlay = _SearchOverlay.none,
                              ),
                              child: Container(color: colors.scrim),
                            ),
                          ),
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: _overlay == _SearchOverlay.time
                                  ? _buildTimeOverlay(context)
                                  : _buildFilterOverlay(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Screen `14 搜索 · 时间筛选` (`15:2938`)
  Widget _buildTimeOverlay(BuildContext context) {
    final colors = context.cashewColors;
    const presets = [
      SearchTimePreset.all,
      SearchTimePreset.thisMonth,
      SearchTimePreset.lastMonth,
      SearchTimePreset.thisYear,
      SearchTimePreset.lastYear,
    ];
    return Container(
      key: const Key('search_time_overlay'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('账单时间', style: CashewTypography.billTitle(color: colors.ink)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final preset in presets)
                  InkWell(
                    key: Key('search_time_preset_${preset.key}'),
                    onTap: () => setState(() {
                      _draftTimePreset = preset;
                      _draftCustomStart = null;
                      _draftCustomEnd = null;
                    }),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 80,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _draftTimePreset == preset
                            ? colors.brandSoftBg
                            : colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        preset.label,
                        style: CashewTypography.labelMedium(
                          color: _draftTimePreset == preset
                              ? colors.brandText
                              : colors.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('自定义日期', style: CashewTypography.billTitle(color: colors.ink)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('search_custom_start_btn'),
                    onTap: () => _openWheelDatePicker(isStart: true),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _draftCustomStart ?? '开始日期',
                        style: CashewTypography.body(
                          color: _draftCustomStart != null
                              ? colors.ink
                              : colors.ink3,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('—', style: TextStyle(color: colors.ink3)),
                ),
                Expanded(
                  child: InkWell(
                    key: const Key('search_custom_end_btn'),
                    onTap: () => _openWheelDatePicker(isStart: false),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _draftCustomEnd ?? '截止日期',
                        style: CashewTypography.body(
                          color: _draftCustomEnd != null
                              ? colors.ink
                              : colors.ink3,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: CashewSecondaryButton(
                    key: const Key('search_time_reset_btn'),
                    outlined: true,
                    borderRadius: 14,
                    minHeight: 44,
                    label: '重置',
                    onPressed: () {
                      setState(() {
                        _draftTimePreset = SearchTimePreset.all;
                        _draftCustomStart = null;
                        _draftCustomEnd = null;
                        _filter = _filter.copyWith(
                          timePreset: SearchTimePreset.all,
                          customStartDate: () => null,
                          customEndDate: () => null,
                        );
                        _overlay = _SearchOverlay.none;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CashewPrimaryButton(
                    key: const Key('search_time_confirm_btn'),
                    label: '确认',
                    borderRadius: 14,
                    onPressed: () {
                      if (_draftTimePreset == SearchTimePreset.custom &&
                          _draftCustomStart != null &&
                          _draftCustomEnd != null &&
                          _draftCustomStart!.compareTo(_draftCustomEnd!) > 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('开始日期不能晚于截止日期')),
                        );
                        return;
                      }
                      setState(() {
                        _filter = _filter.copyWith(
                          timePreset: _draftTimePreset,
                          customStartDate: () => _draftCustomStart,
                          customEndDate: () => _draftCustomEnd,
                        );
                        _overlay = _SearchOverlay.none;
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Screen `15 搜索 · 筛选` (`15:2976`) — bill types include `转账` per `docs/design.md` §11!
  Widget _buildFilterOverlay(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      key: const Key('search_filter_overlay'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              key: const Key('search_filter_asset_row'),
              onTap: _openAssetPicker,
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Text(
                      '资产',
                      style: CashewTypography.detailRow(color: colors.ink),
                    ),
                    const Spacer(),
                    if (_draftAccountIds.isNotEmpty)
                      Text(
                        '已选 ${_draftAccountIds.length} 项',
                        style: CashewTypography.captionMedium(
                          color: colors.brandText,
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
            Container(height: 1, color: colors.divider),
            InkWell(
              key: const Key('search_filter_category_row'),
              onTap: _openCategoryPicker,
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Text(
                      '分类',
                      style: CashewTypography.detailRow(color: colors.ink),
                    ),
                    const Spacer(),
                    if (_draftCategoryIds.isNotEmpty)
                      Text(
                        '已选 ${_draftCategoryIds.length} 项',
                        style: CashewTypography.captionMedium(
                          color: colors.brandText,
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
            Container(height: 1, color: colors.divider),
            const SizedBox(height: 12),
            Text('金额范围', style: CashewTypography.billTitle(color: colors.ink)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: TextField(
                      key: const Key('search_min_amount_input'),
                      controller: _minAmtCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: CashewTypography.body(color: colors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '最小金额',
                        hintStyle: CashewTypography.caption(color: colors.ink3),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('~', style: TextStyle(color: colors.ink3)),
                ),
                Expanded(
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: TextField(
                      key: const Key('search_max_amount_input'),
                      controller: _maxAmtCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: CashewTypography.body(color: colors.ink),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '最大金额',
                        hintStyle: CashewTypography.caption(color: colors.ink3),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('账单类型', style: CashewTypography.billTitle(color: colors.ink)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final bt in SearchBillType.values)
                  InkWell(
                    key: Key('search_bill_type_${bt.key}'),
                    onTap: () => setState(() => _draftBillType = bt),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _draftBillType == bt
                            ? colors.brandSoftBg
                            : colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        bt.label,
                        style: CashewTypography.labelMedium(
                          color: _draftBillType == bt
                              ? colors.brandText
                              : colors.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: CashewSecondaryButton(
                    key: const Key('search_filter_reset_btn'),
                    outlined: true,
                    borderRadius: 14,
                    minHeight: 44,
                    label: '重置',
                    onPressed: () {
                      _minAmtCtrl.clear();
                      _maxAmtCtrl.clear();
                      setState(() {
                        _draftAccountIds = {};
                        _draftCategoryIds = {};
                        _draftBillType = SearchBillType.all;
                        _filter = _filter.copyWith(
                          accountIds: const {},
                          categoryIds: const {},
                          minAmountCent: () => null,
                          maxAmountCent: () => null,
                          billType: SearchBillType.all,
                        );
                        _overlay = _SearchOverlay.none;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CashewPrimaryButton(
                    key: const Key('search_filter_confirm_btn'),
                    label: '确定',
                    borderRadius: 14,
                    onPressed: () {
                      final minAmt = _parseOptionalCents(_minAmtCtrl.text);
                      final maxAmt = _parseOptionalCents(_maxAmtCtrl.text);
                      if (_minAmtCtrl.text.trim().isNotEmpty &&
                          minAmt == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('最小金额格式无效')),
                        );
                        return;
                      }
                      if (_maxAmtCtrl.text.trim().isNotEmpty &&
                          maxAmt == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('最大金额格式无效')),
                        );
                        return;
                      }
                      if (minAmt != null && maxAmt != null && minAmt > maxAmt) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('最小金额不能大于最大金额')),
                        );
                        return;
                      }
                      setState(() {
                        _filter = _filter.copyWith(
                          accountIds: {..._draftAccountIds},
                          categoryIds: {..._draftCategoryIds},
                          minAmountCent: () => minAmt,
                          maxAmountCent: () => maxAmt,
                          billType: _draftBillType,
                        );
                        _overlay = _SearchOverlay.none;
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Header pill for sheet secondary actions (Figma 16-19: white r=17 pill).
ButtonStyle _sheetPillStyle(CashewColors colors) => TextButton.styleFrom(
  backgroundColor: colors.surfaceCard,
  foregroundColor: colors.ink,
  padding: const EdgeInsets.symmetric(horizontal: 16),
  minimumSize: const Size(0, 34),
  shape: const StadiumBorder(),
);

class _FilterBarTab extends StatelessWidget {
  const _FilterBarTab({
    super.key,
    required this.label,
    required this.active,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final fg = active ? colors.brandText : colors.ink;
    return InkWell(
      onTap: onTap,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.cjk(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
            Icon(
              expanded
                  ? Icons.arrow_drop_up_rounded
                  : Icons.arrow_drop_down_rounded,
              size: 22,
              color: fg,
            ),
          ],
        ),
      ),
    );
  }
}

sealed class _SearchFlatRow {
  const _SearchFlatRow();
}

class _SearchMonthHeaderRow extends _SearchFlatRow {
  const _SearchMonthHeaderRow({
    required this.group,
    required this.isFirstGroup,
  });

  final SearchMonthGroup group;
  final bool isFirstGroup;
}

class _SearchTxItemRow extends _SearchFlatRow {
  const _SearchTxItemRow({
    required this.tx,
    required this.isFirstInGroup,
    required this.isLastInGroup,
  });

  final LocalTransaction tx;
  final bool isFirstInGroup;
  final bool isLastInGroup;
}

class _SearchMonthHeaderSlice extends StatelessWidget {
  const _SearchMonthHeaderSlice({
    required this.group,
    required this.topSpacing,
  });

  final SearchMonthGroup group;
  final double topSpacing;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      margin: EdgeInsets.only(top: topSpacing),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.card),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 2),
            blurRadius: 10,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                group.yearMonthLabel,
                style: CashewTypography.numeric(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '收:${CashewMoneyFormat.formatCents(group.incomeCent)}  支:${CashewMoneyFormat.formatCents(group.expenseCent)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  softWrap: false,
                  style: CashewTypography.numeric(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    color: colors.ink3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: colors.divider),
        ],
      ),
    );
  }
}

class _SearchTxSlice extends StatelessWidget {
  const _SearchTxSlice({
    required this.tx,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.catById,
    required this.accById,
    required this.resolveAccountName,
    required this.txById,
    required this.refundedCent,
    required this.onTap,
  });

  final LocalTransaction tx;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final Map<String, LocalCategory> catById;
  final Map<String, LocalAccount> accById;
  final String? Function(String? accountId, {String? ledgerId})
      resolveAccountName;
  final Map<String, LocalTransaction> txById;
  final int refundedCent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: isLastInGroup
            ? const BorderRadius.vertical(
                bottom: Radius.circular(CashewRadius.card),
              )
            : null,
      ),
      padding: EdgeInsets.fromLTRB(16, 0, 16, isLastInGroup ? 8 : 0),
      child: Column(
        children: [
          if (!isFirstInGroup)
            Padding(
              padding: const EdgeInsets.only(left: 50),
              child: Container(height: 1, color: colors.divider),
            ),
          BillTransactionRow(
            tx: tx,
            categoryById: catById,
            accountById: accById,
            resolveAccountName: resolveAccountName,
            txById: txById,
            refundedCent: refundedCent,
            searchResult: true,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

/// Screen `16 筛选 · 关联资产` (`15:3023`)
class _FilterAssetSheet extends StatefulWidget {
  const _FilterAssetSheet({
    required this.controller,
    required this.accounts,
    required this.ledgerIds,
    required this.initialSelected,
  });

  final CashewAppController controller;
  final List<LocalAccount> accounts;
  final Set<String> ledgerIds;
  final Set<String> initialSelected;

  static Future<Set<String>?> show(
    BuildContext context, {
    required CashewAppController controller,
    required List<LocalAccount> accounts,
    required Set<String> ledgerIds,
    required Set<String> initialSelected,
  }) {
    return showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _FilterAssetSheet(
        controller: controller,
        accounts: accounts,
        ledgerIds: ledgerIds,
        initialSelected: initialSelected,
      ),
    );
  }

  @override
  State<_FilterAssetSheet> createState() => _FilterAssetSheetState();
}

class _FilterAssetSheetState extends State<_FilterAssetSheet> {
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelected};
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final accounts = widget.accounts;
    if (accounts.isEmpty) {
      return CashewBottomSheetShell(
        title: '关联资产',
        onClose: () => Navigator.of(context).pop(),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              widget.ledgerIds.isEmpty ? '暂无可选账户' : '暂无可选的绑定账户',
              style: CashewTypography.body(color: colors.ink2),
            ),
            for (final ledger in widget.controller.ledgers.where(
              (l) => widget.ledgerIds.contains(l.id),
            ))
              TextButton(
                onPressed: () {
                  final nav = Navigator.of(context);
                  final ctrl = widget.controller;
                  nav.pop();
                  nav.push(
                    MaterialPageRoute<void>(
                      builder: (_) => LedgerBoundAccountsScreen(
                        controller: ctrl,
                        ledgerId: ledger.id,
                      ),
                    ),
                  );
                },
                child: Text('前往「${ledger.name}」绑定账户'),
              ),
          ],
        ),
      );
    }
    final overview = widget.controller.netWorthOverview;
    final metrics = widget.controller.creditCardMetricsById;

    return CashewBottomSheetShell(
      title: '关联资产',
      trailing: TextButton(
        key: const Key('filter_asset_confirm_btn'),
        style: _sheetPillStyle(colors),

        onPressed: () => Navigator.of(context).pop(_selected),
        child: Text(
          '确定',
          style: CashewTypography.labelMedium(color: colors.ink),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(18),
        ),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: accounts.length,
          separatorBuilder: (_, _) => Divider(height: 1, color: colors.divider),
          itemBuilder: (context, index) {
            final acc = accounts[index];
            final checked = _selected.contains(acc.id);
            final bal =
                overview.balanceCentByAccountId[acc.id] ??
                acc.openingBalanceCent;
            final avail = metrics[acc.id]?.availableCreditCent;
            final sub = avail != null
                ? '可用:${CashewMoneyFormat.formatCents(avail)}'
                : (acc.note?.isNotEmpty == true
                      ? acc.note!
                      : AccountCatalog.iconDisplayLabel(
                          acc.iconKey,
                          acc.subType,
                        ));
            return InkWell(
              onTap: () => setState(() {
                if (checked) {
                  _selected.remove(acc.id);
                } else {
                  _selected.add(acc.id);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    CashewAccountIcon(
                      iconKey: acc.iconKey,
                      subType: acc.subType,
                      size: 34,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acc.name,
                            style: CashewTypography.billTitle(
                              color: colors.ink,
                            ),
                          ),
                          Text(
                            sub,
                            style: CashewTypography.caption(color: colors.ink3),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CashewMoneyFormat.formatCents(bal),
                      style: CashewTypography.billAmount(color: colors.ink),
                    ),
                    const SizedBox(width: 8),
                    Checkbox(
                      value: checked,
                      onChanged: (_) => setState(() {
                        if (checked) {
                          _selected.remove(acc.id);
                        } else {
                          _selected.add(acc.id);
                        }
                      }),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Screen `17 筛选 · 分类` (`15:3097`) — strictly expense & income two-level categories only (`docs/design.md` §11).
class _FilterCategorySheet extends StatefulWidget {
  const _FilterCategorySheet({
    required this.categories,
    required this.initialSelected,
  });

  final List<LocalCategory> categories;
  final Set<String> initialSelected;

  static Future<Set<String>?> show(
    BuildContext context, {
    required List<LocalCategory> categories,
    required Set<String> initialSelected,
  }) {
    return showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _FilterCategorySheet(
        categories: categories,
        initialSelected: initialSelected,
      ),
    );
  }

  @override
  State<_FilterCategorySheet> createState() => _FilterCategorySheetState();
}

class _FilterCategorySheetState extends State<_FilterCategorySheet> {
  late Set<String> _selected;
  final Set<String> _expandedRoots = {};

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelected};
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final roots = widget.categories
        .where(
          (c) =>
              c.parentId == null &&
              (c.kind == 'expense' || c.kind == 'income') &&
              c.deletedAt == null,
        )
        .toList();
    final childrenByParent = <String, List<LocalCategory>>{};
    for (final c in widget.categories) {
      if (c.parentId != null && c.deletedAt == null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    return CashewBottomSheetShell(
      key: const Key('filter_category_sheet'),
      title: '分类',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            style: _sheetPillStyle(colors),
            onPressed: () => setState(() => _selected.clear()),
            child: Text(
              '重置',
              style: CashewTypography.labelMedium(color: colors.ink2),
            ),
          ),
          const SizedBox(width: 4),
          FilledButton(
            key: const Key('filter_category_confirm_btn'),
            onPressed: () => Navigator.of(context).pop(_selected),
            style: FilledButton.styleFrom(
              backgroundColor: colors.brandGradientStart,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 34),
            ),
            child: const Text('确定'),
          ),
        ],
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final root in roots) ...[
                _buildRootTile(
                  context,
                  root,
                  childrenByParent[root.id] ?? const [],
                ),
                Divider(height: 1, color: colors.divider),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRootTile(
    BuildContext context,
    LocalCategory root,
    List<LocalCategory> children,
  ) {
    final colors = context.cashewColors;
    final checked = _selected.contains(root.id);
    final expanded = _expandedRoots.contains(root.id);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  root.name.substring(0, 1),
                  style: CashewTypography.captionMedium(color: colors.ink2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: children.isEmpty
                      ? null
                      : () => setState(() {
                          if (expanded) {
                            _expandedRoots.remove(root.id);
                          } else {
                            _expandedRoots.add(root.id);
                          }
                        }),
                  child: Row(
                    children: [
                      Text(
                        root.name,
                        style: CashewTypography.detailRow(color: colors.ink),
                      ),
                      const Spacer(),
                      if (children.isNotEmpty)
                        Icon(
                          expanded
                              ? Icons.expand_more_rounded
                              : Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.ink3,
                        ),
                    ],
                  ),
                ),
              ),
              Checkbox(
                value: checked,
                onChanged: (_) => setState(() {
                  if (checked) {
                    _selected.remove(root.id);
                  } else {
                    _selected.add(root.id);
                  }
                }),
              ),
            ],
          ),
        ),
        if (expanded && children.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 44, right: 14, bottom: 8),
            child: Column(
              children: [
                for (final child in children)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          child.name,
                          style: CashewTypography.body(color: colors.ink2),
                        ),
                      ),
                      Checkbox(
                        value: _selected.contains(child.id),
                        onChanged: (_) => setState(() {
                          if (_selected.contains(child.id)) {
                            _selected.remove(child.id);
                          } else {
                            _selected.add(child.id);
                          }
                        }),
                      ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Screen `18 搜索 · 选择账本` (`15:3205`) — incl. 全选, hidden ledgers, and 个人记录!
class _SearchLedgerSheet extends StatefulWidget {
  const _SearchLedgerSheet({
    required this.controller,
    required this.initialLedgerIds,
    required this.initialIncludePersonal,
  });

  final CashewAppController controller;
  final Set<String> initialLedgerIds;
  final bool initialIncludePersonal;

  static Future<({Set<String> ledgerIds, bool includePersonal})?> show(
    BuildContext context, {
    required CashewAppController controller,
    required Set<String> initialLedgerIds,
    required bool initialIncludePersonal,
  }) {
    return showModalBottomSheet<
      ({Set<String> ledgerIds, bool includePersonal})
    >(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => _SearchLedgerSheet(
        controller: controller,
        initialLedgerIds: initialLedgerIds,
        initialIncludePersonal: initialIncludePersonal,
      ),
    );
  }

  @override
  State<_SearchLedgerSheet> createState() => _SearchLedgerSheetState();
}

class _SearchLedgerSheetState extends State<_SearchLedgerSheet> {
  late Set<String> _selectedIds;
  late bool _includePersonal;

  @override
  void initState() {
    super.initState();
    _selectedIds = {...widget.initialLedgerIds};
    _includePersonal = widget.initialIncludePersonal;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ledgers = widget.controller.ledgers;
    final txCountByLedger = <String, int>{};
    for (final tx in widget.controller.allTransactions) {
      if (tx.deletedAt == null && tx.ledgerId != null) {
        txCountByLedger[tx.ledgerId!] =
            (txCountByLedger[tx.ledgerId!] ?? 0) + 1;
      }
    }

    return CashewBottomSheetShell(
      title: '选择账本',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            key: const Key('search_ledger_select_all_btn'),
            style: _sheetPillStyle(colors),

            onPressed: () => setState(() {
              // Select all non-hidden ledgers + personal records; hidden ledgers remain opt-in (§11)
              _selectedIds = {
                for (final l in ledgers)
                  if (l.hiddenAt == null) l.id,
              };
              _includePersonal = true;
            }),
            child: Text(
              '全选',
              style: CashewTypography.labelMedium(color: colors.ink),
            ),
          ),
          const SizedBox(width: 4),
          FilledButton(
            key: const Key('search_ledger_confirm_btn'),
            onPressed: () => Navigator.of(
              context,
            ).pop((ledgerIds: _selectedIds, includePersonal: _includePersonal)),
            style: FilledButton.styleFrom(
              backgroundColor: colors.brandGradientStart,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 34),
            ),
            child: const Text('确定'),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < ledgers.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.divider),
              _buildLedgerRow(
                context,
                ledgers[i],
                txCountByLedger[ledgers[i].id] ?? 0,
                i,
              ),
            ],
            Divider(height: 1, color: colors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 30,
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
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '个人记录',
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                        Text(
                          '无账本转账与离队归档',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ),
                  ),
                  Checkbox(
                    key: const Key('search_personal_records_checkbox'),
                    value: _includePersonal,
                    onChanged: (v) =>
                        setState(() => _includePersonal = v ?? false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLedgerRow(
    BuildContext context,
    LocalLedger ledger,
    int count,
    int idx,
  ) {
    final colors = context.cashewColors;
    final checked = _selectedIds.contains(ledger.id);
    final swatchColors = [
      const Color(0xFF1D74F5),
      const Color(0xFF28B5E8),
      const Color(0xFF2ECC8F),
      const Color(0xFF8B5CF6),
    ];
    final tagText = ledger.isInitial
        ? '初始账本'
        : (ledger.hiddenAt != null ? '已隐藏 · 共 $count 笔' : '共 $count 笔');

    return InkWell(
      onTap: () => setState(() {
        if (checked) {
          _selectedIds.remove(ledger.id);
        } else {
          _selectedIds.add(ledger.id);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 30,
              decoration: BoxDecoration(
                color: swatchColors[idx % swatchColors.length],
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ledger.name,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.incomeSoftBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tagText,
                      style: CashewTypography.cjk(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: colors.income,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Checkbox(
              value: checked,
              onChanged: (_) => setState(() {
                if (checked) {
                  _selectedIds.remove(ledger.id);
                } else {
                  _selectedIds.add(ledger.id);
                }
              }),
            ),
          ],
        ),
      ),
    );
  }
}
