import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/contracts/contracts.dart';
import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/account_catalog.dart';
import '../../core/domain/cashew_clock.dart';
import '../../core/domain/credit_card_engine.dart';
import '../../core/domain/csv_codec_engine.dart';
import '../../core/domain/saving_plan_engine.dart';
import '../../core/network/app_update_service.dart';
import '../../core/network/network.dart';
import '../../core/storage/storage.dart';
import '../../core/sync/sync.dart';

/// Built-in cover presets. v1 has NO image upload (docs/design.md §3.4);
/// keys mirror the server-side whitelist in `LedgerManagementService`.
const List<String> kCashewCoverKeys = [
  'cover_electric_blue',
  'cover_ocean_wave',
  'cover_sunset_glass',
];

/// Built-in ledger type presets with Chinese labels (server whitelist: same order).
const List<({String key, String label})> kCashewLedgerTypes = [
  (key: 'daily', label: '日常'),
  (key: 'travel', label: '旅行'),
  (key: 'side_hustle', label: '副业'),
  (key: 'family', label: '家庭'),
  (key: 'custom', label: '自定义'),
];

/// Preserved command_id + frozen preview snapshot for idempotent retry after
/// uncertain/lost network receipt (§6.5 / §7.4).
class PendingLedgerCommand {
  const PendingLedgerCommand({
    required this.commandId,
    required this.previewSnapshot,
  });

  final String commandId;
  final Map<String, dynamic> previewSnapshot;
}

/// Distinguishes authoritative server commit from subsequent local sync (§6.5 / §7.4).
class LedgerCommandOutcome {
  const LedgerCommandOutcome({
    required this.count,
    required this.serverCommitted,
    required this.localSynced,
    this.syncErrorMessage,
  });

  final int count;
  final bool serverCommitted;
  final bool localSynced;
  final String? syncErrorMessage;
}

class CsvServerPrecheckResult {
  CsvServerPrecheckResult._(
    this._response,
    this._input,
    this._session,
    this._ledger,
  );

  final CsvPrecheckResponse _response;
  final (String, bool, String?) _input;
  final ServerSession _session;
  final LocalLedger? _ledger;
  final _attempts = <(bool, String?), String>{};

  bool get canImport =>
      _response.canImport &&
      !hasErrors &&
      (_response.previewId?.isNotEmpty ?? false);
  int get totalRows => _response.totalDataRows;
  int get insertableRows => _response.insertCount;
  int get skippedDuplicates => _response.skipDuplicateCount;
  int get errorCount => _response.errorCount;
  bool get requiresUnkeyedConfirmation => _response.requiresUnkeyedConfirmation;
  int get unkeyedRowCount => _response.unkeyedRowCount;
  List<CsvOpeningDateWarning> get openingDateWarnings =>
      _response.openingDateWarnings;
  List<CsvLineError> get issues => _response.errors;
  bool get hasErrors => issues.isNotEmpty || errorCount > 0;
}

class AccountOpeningShiftMutation {
  const AccountOpeningShiftMutation({
    required this.account,
    required this.newOpeningBalanceCent,
    required this.newOpeningEffectiveDate,
  });

  final LocalAccount account;
  final int newOpeningBalanceCent;
  final String newOpeningEffectiveDate;
}

class CsvExportResult {
  const CsvExportResult({
    required this.csv,
    required this.isServerAuthoritative,
  });

  final String csv;
  final bool isServerAuthoritative;
}

typedef ServerConnectionResult = ({
  bool ok,
  String message,
  ServerCompatibilityIssue? issue,
});

/// Root application controller coordinating pre-login server verification,
/// auth bootstrap, local drift SQLite persistence, and device theme preferences.
class CashewAppController extends ChangeNotifier {
  CashewAppController({
    required this.database,
    required this.apiClient,
    this.appUpdates,
    TokenSecureStore? tokenStore,
    LocalPreferencesRepository? preferencesRepository,
    SessionStorageRepository? sessionRepository,
    AccountRepository? accountRepository,
    TransactionRepository? transactionRepository,
    CategoryRepository? categoryRepository,
    AuthTokenCoordinator? tokenCoordinator,
    SyncEngine? syncEngine,
    ConflictResolutionService? conflictResolutionService,
    Uuid? uuid,
  }) : preferencesRepository =
           preferencesRepository ?? LocalPreferencesRepository(database),
       sessionRepository =
           sessionRepository ??
           SessionStorageRepository(database, tokenStore: tokenStore),
       accountRepository = accountRepository ?? AccountRepository(database),
       transactionRepository =
           transactionRepository ?? TransactionRepository(database),
       categoryRepository = categoryRepository ?? CategoryRepository(database),
       conflictResolutionService =
           conflictResolutionService ?? ConflictResolutionService(database),
       _uuid = uuid ?? const Uuid() {
    this.tokenCoordinator =
        tokenCoordinator ??
        AuthTokenCoordinator(
          apiClient: apiClient,
          sessionRepository: this.sessionRepository,
        );
    this.syncEngine =
        syncEngine ??
        SyncEngine(
          database: database,
          apiClient: apiClient,
          sessionRepository: this.sessionRepository,
          tokenCoordinator: this.tokenCoordinator,
        );
  }

  final CashewDatabase database;
  final CashewApiClient apiClient;
  final AppUpdateService? appUpdates;
  final LocalPreferencesRepository preferencesRepository;
  final SessionStorageRepository sessionRepository;
  final AccountRepository accountRepository;
  final TransactionRepository transactionRepository;
  final CategoryRepository categoryRepository;
  late final AuthTokenCoordinator tokenCoordinator;
  late final SyncEngine syncEngine;
  final ConflictResolutionService conflictResolutionService;
  final Uuid _uuid;

  int _dataRevision = 0;
  int get dataRevision => _dataRevision;

  int _connectionTestGen = 0;
  int _selectLedgerGen = 0;

  // Lazy caches keyed by (_dataRevision, todayBizDate / period args).
  (int, String)? _netWorthCacheKey;
  NetWorthOverview? _netWorthCache;

  (int, String)? _creditMetricsCacheKey;
  Map<String, CreditCardDerivedMetrics>? _creditMetricsCache;

  (int, String)? _savingPlansCacheKey;
  SavingPlansOverview? _savingPlansCache;

  (int, BillViewMode, int, int, String?)? _filteredTxCacheKey;
  List<LocalTransaction>? _filteredTxCache;

  int _refundStatsCacheRev = -1;
  Map<String, ({int count, int refundedCent})>? _refundStatsCache;

  void _bumpDataRevision() {
    _dataRevision++;
  }

  Future<SyncResult>? _runningSync;
  bool get isSyncing => _runningSync != null;
  bool _loggingOut = false;
  bool get isLoggingOut => _loggingOut;

  SyncResult? _lastSyncResult;
  SyncResult? get lastSyncResult => _lastSyncResult;

  String? _lastSyncError;
  String? get lastSyncError => _lastSyncError;

  ServerConnectionResult? _activeServerConnectionStatus;
  ServerConnectionResult? get activeServerConnectionStatus =>
      _activeServerConnectionStatus;

  bool _isTestingActiveServerConnection = false;
  bool get isTestingActiveServerConnection => _isTestingActiveServerConnection;

  int _pendingOutboxCount = 0;
  int get pendingOutboxCount => _pendingOutboxCount;

  List<SyncConflictDraft> _openConflictDrafts = const [];
  List<SyncConflictDraft> get openConflictDrafts => _openConflictDrafts;

  List<OutboxMutation> _networkFailedOutbox = const [];
  List<OutboxMutation> get networkFailedOutbox => _networkFailedOutbox;

  int get pendingAttentionCount =>
      _openConflictDrafts.length + _networkFailedOutbox.length;

  int get unsentDraftsCount => _pendingOutboxCount + _openConflictDrafts.length;

  bool _isInitializing = true;
  bool get isInitializing => _isInitializing;

  AppThemePreference _themePreference = AppThemePreference.system;
  AppThemePreference get themePreference => _themePreference;

  BillViewMode _billViewMode = BillViewMode.all;
  BillViewMode get billViewMode => _billViewMode;

  int _billSelectedYear = CashewClock.nowShanghai().year;
  int get billSelectedYear => _billSelectedYear;

  int _billSelectedMonth = CashewClock.nowShanghai().month;
  int get billSelectedMonth => _billSelectedMonth;

  bool _privacyMasked = false;
  bool get privacyMasked => _privacyMasked;

  final Map<String, bool> _assetGroupCollapsed = {};
  bool isAssetGroupCollapsed(String groupKey) =>
      _assetGroupCollapsed[groupKey] ?? false;

  List<LocalCategory> _allCategories = const [];
  List<LocalCategory> get allCategories => _allCategories;

  List<LocalSavingPlan> _savingPlans = const [];
  List<LocalSavingPlan> get savingPlans => _savingPlans;

  List<LocalAccountAdjustment> _accountAdjustments = const [];
  List<LocalAccountAdjustment> get accountAdjustments => _accountAdjustments;

  List<LocalAccountValuation> _accountValuations = const [];
  List<LocalAccountValuation> get accountValuations => _accountValuations;

  List<RecurringTaskDto> _recurringTasks = const [];
  List<RecurringTaskDto> get recurringTasks => _recurringTasks;

  List<SyncCursor> _syncCursors = const [];
  List<SyncCursor> get syncCursors => _syncCursors;

  String _lastServerUrl = '';
  String get lastServerUrl => _lastServerUrl;

  String? _verifiedServerUrl;
  String? get verifiedServerUrl => _verifiedServerUrl;

  MetaResponse? _verifiedMeta;
  MetaResponse? get verifiedMeta => _verifiedMeta;

  bool _isTestingConnection = false;
  bool get isTestingConnection => _isTestingConnection;

  String? _connectionError;
  String? get connectionError => _connectionError;

  ServerCompatibilityIssue? _connectionCompatibilityIssue;
  ServerCompatibilityIssue? get connectionCompatibilityIssue =>
      _connectionCompatibilityIssue;

  bool _isSubmittingAuth = false;
  bool get isSubmittingAuth => _isSubmittingAuth;

  String? _authError;
  String? get authError => _authError;

  ServerSession? _activeSession;
  ServerSession? get activeSession => _activeSession;
  bool get isAuthenticated =>
      _activeSession != null &&
      _lastSyncResult?.phase != SyncPhase.authRequired;

  List<LocalLedger> _ledgers = const [];
  List<LocalLedger> get ledgers => _ledgers;

  /// Ledgers the current user has NOT hidden (personal `hidden_at` only).
  List<LocalLedger> get visibleLedgers =>
      _ledgers.where((l) => l.hiddenAt == null).toList(growable: false);

  /// Ledgers folded into 「已隐藏账本」; restorable, balances unaffected.
  List<LocalLedger> get hiddenLedgers =>
      _ledgers.where((l) => l.hiddenAt != null).toList(growable: false);

  String? _selectedLedgerId;
  String? get selectedLedgerId => _selectedLedgerId;

  LocalLedger? get selectedLedger {
    final visible = visibleLedgers;
    if (visible.isEmpty) return null;
    if (_selectedLedgerId == null) return visible.first;
    for (final ledger in visible) {
      if (ledger.id == _selectedLedgerId) return ledger;
    }
    return visible.first;
  }

  List<LocalCategory> _categories = const [];
  List<LocalCategory> get categories => _categories;

  List<LocalAccount> _accounts = const [];
  List<LocalAccount> get accounts => _accounts;

  Map<String, List<LocalLedgerBoundAccount>> _boundAccountsByLedger = const {};
  Map<String, List<LocalLedgerBoundAccount>> get boundAccountsByLedger =>
      _boundAccountsByLedger;

  List<LocalLedgerBoundAccount> boundAccountsForLedger(
    String ledgerId, {
    bool activeOnly = false,
  }) {
    final rows = _boundAccountsByLedger[ledgerId] ?? const [];
    if (!activeOnly) return rows;
    return rows.where((b) => b.archivedAt == null).toList(growable: false);
  }

  /// Resolves the selectable accounts inside a ledger context (Q1=A, Q3=A, Q5=A):
  /// - [ownAccounts]: caller's own active personal accounts bound to [ledgerId].
  /// - [memberAccounts]: other members' active bound accounts (only populated when
  ///   [allowMemberInflow] is true, i.e., transfer-in / income / refund).
  ({
    List<LocalAccount> ownAccounts,
    List<LocalLedgerBoundAccount> memberAccounts,
  })
  selectableAccountsForLedger(
    String ledgerId, {
    bool allowMemberInflow = false,
  }) {
    final userId = _activeSession?.userId;
    final bound = boundAccountsForLedger(ledgerId, activeOnly: true);
    final boundIds = bound.map((b) => b.accountId).toSet();
    final ownAccounts = _accounts
        .where(
          (a) =>
              a.archivedAt == null &&
              a.deletedAt == null &&
              boundIds.contains(a.id),
        )
        .toList(growable: false);
    final memberAccounts = allowMemberInflow
        ? bound
              .where((b) => userId == null || b.ownerUserId != userId)
              .toList(growable: false)
        : const <LocalLedgerBoundAccount>[];
    return (ownAccounts: ownAccounts, memberAccounts: memberAccounts);
  }

  LocalLedgerBoundAccount? findBoundAccount(
    String accountId, {
    String? ledgerId,
  }) {
    if (ledgerId != null) {
      for (final b in boundAccountsForLedger(ledgerId)) {
        if (b.accountId == accountId) return b;
      }
    }
    for (final list in _boundAccountsByLedger.values) {
      for (final b in list) {
        if (b.accountId == accountId) return b;
      }
    }
    return null;
  }

  String? displayAccountName(String? accountId, {String? ledgerId}) {
    if (accountId == null) return null;
    for (final a in _accounts) {
      if (a.id == accountId) return a.name;
    }
    final bound = findBoundAccount(accountId, ledgerId: ledgerId);
    if (bound != null) {
      return '${bound.ownerNickname}·${bound.name}';
    }
    return null;
  }

  bool isOwnAccount(String accountId) =>
      _accounts.any((a) => a.id == accountId && a.deletedAt == null);

  List<LocalTransaction> _allTransactions = const [];
  List<LocalTransaction> get allTransactions => _allTransactions;

  List<LocalTransaction> _ledgerTransactions = const [];
  List<LocalTransaction> get ledgerTransactions => _ledgerTransactions;

  String get todayBizDate => CashewClock.todayBizDate();

  /// Unified truthful sync status for Profile (`08 我的`) and Server Settings (`27`).
  ({String label, String tone}) get syncStatusSummary {
    if (isSyncing) return (label: '同步中', tone: 'pending');
    final compatibility = _lastSyncResult?.compatibilityIssue;
    if (compatibility != null) {
      final label = switch (compatibility) {
        ServerCompatibilityIssue.appUpgrade => 'App 需升级',
        ServerCompatibilityIssue.serverUpgrade => '服务端需升级',
        ServerCompatibilityIssue.unverified => '版本检查失败',
      };
      return (label: label, tone: 'error');
    }
    if (_lastSyncError != null) return (label: '同步异常', tone: 'error');
    if (pendingAttentionCount > 0) {
      return (label: '待处理 $pendingAttentionCount', tone: 'pending');
    }
    if (_pendingOutboxCount > 0) {
      return (label: '待同步 $_pendingOutboxCount', tone: 'pending');
    }
    if (_lastSyncResult == null && _syncCursors.isEmpty) {
      return (label: '未同步', tone: 'pending');
    }
    return (label: '已同步', tone: 'synced');
  }

  NetWorthOverview get netWorthOverview {
    final today = todayBizDate;
    final key = (_dataRevision, today);
    if (_netWorthCacheKey == key && _netWorthCache != null) {
      return _netWorthCache!;
    }
    final computed = netWorthOverviewAsOf(today);
    _netWorthCacheKey = key;
    _netWorthCache = computed;
    return computed;
  }

  /// Pre-aggregated active refund count & total cents keyed by original expense ID.
  /// Cached per [_dataRevision] for O(1) lookup in bill rows & detail sheets.
  Map<String, ({int count, int refundedCent})> get refundStatsByOriginalId {
    if (_refundStatsCacheRev == _dataRevision && _refundStatsCache != null) {
      return _refundStatsCache!;
    }
    final counts = <String, int>{};
    final totals = <String, BigInt>{};
    for (final tx in _allTransactions) {
      if (tx.deletedAt != null ||
          tx.scope != 'ledger' ||
          tx.type != 'refund' ||
          tx.originalTransactionId == null) {
        continue;
      }
      final origId = tx.originalTransactionId!;
      counts[origId] = (counts[origId] ?? 0) + 1;
      totals[origId] =
          (totals[origId] ?? BigInt.zero) + BigInt.from(tx.amountCent);
    }
    final map = <String, ({int count, int refundedCent})>{
      for (final entry in counts.entries)
        entry.key: (
          count: entry.value,
          refundedCent: AccountBalanceOverflow.checkedCents(totals[entry.key]!),
        ),
    };
    _refundStatsCacheRev = _dataRevision;
    _refundStatsCache = map;
    return map;
  }

  NetWorthOverview netWorthOverviewAsOf(String asOfDate) {
    return AccountBalanceEngine.computeNetWorthOverview(
      accounts: _accounts
          .map(
            (a) => BalanceAccountInput(
              id: a.id,
              accountGroup: a.accountGroup,
              includeInNetWorth: a.includeInNetWorth,
              openingBalanceCent: a.openingBalanceCent,
              openingEffectiveDate: a.openingEffectiveDate,
              archivedAt: a.archivedAt,
              deletedAt: a.deletedAt,
            ),
          )
          .toList(growable: false),
      transactions: _toBalanceInputs(_allTransactions),
      adjustments: _accountAdjustments
          .map(
            (adj) => BalanceAdjustmentInput(
              id: adj.id,
              accountId: adj.accountId,
              deltaCent: adj.deltaCent,
              effectiveDate: adj.effectiveDate,
              deletedAt: adj.deletedAt,
            ),
          )
          .toList(growable: false),
      valuations: _toValuationInputs(),
      asOfDate: asOfDate,
    );
  }

  List<BalanceValuationInput> _toValuationInputs() {
    return _accountValuations
        .map(
          (val) => BalanceValuationInput(
            id: val.id,
            accountId: val.accountId,
            deltaCent: val.deltaCent,
            effectiveDate: val.effectiveDate,
            deletedAt: val.deletedAt,
          ),
        )
        .toList(growable: false);
  }

  /// Computes period opening/closing/delta balances for Statistics
  /// (`docs/design.md` §12).
  ///
  /// - When [accountIds] is non-empty, includes those own non-deleted accounts.
  /// - Else when [ledgerIds] is non-empty, includes own non-deleted accounts
  ///   bound to any of those ledgers (including archived, excluding other
  ///   members' accounts).
  /// - Else includes all own non-deleted accounts.
  PeriodBalanceSummary? periodBalanceSummary({
    Set<String> ledgerIds = const {},
    Set<String> accountIds = const {},
    String? startDate,
    String? endDate,
  }) {
    final Set<String> targetIds;
    if (accountIds.isNotEmpty) {
      targetIds = accountIds;
    } else if (ledgerIds.isNotEmpty) {
      targetIds = <String>{
        for (final lid in ledgerIds)
          for (final b in boundAccountsForLedger(lid)) b.accountId,
      };
    } else {
      targetIds = {for (final a in _accounts) a.id};
    }

    final scopedAccounts = _accounts
        .where((a) => a.deletedAt == null && targetIds.contains(a.id))
        .map(
          (a) => BalanceAccountInput(
            id: a.id,
            accountGroup: a.accountGroup,
            includeInNetWorth: a.includeInNetWorth,
            openingBalanceCent: a.openingBalanceCent,
            openingEffectiveDate: a.openingEffectiveDate,
            archivedAt: a.archivedAt,
            deletedAt: a.deletedAt,
          ),
        )
        .toList(growable: false);

    if (scopedAccounts.isEmpty) return null;

    return AccountBalanceEngine.computePeriodBalanceSummary(
      accounts: scopedAccounts,
      transactions: _toBalanceInputs(_allTransactions),
      adjustments: _accountAdjustments
          .map(
            (adj) => BalanceAdjustmentInput(
              id: adj.id,
              accountId: adj.accountId,
              deltaCent: adj.deltaCent,
              effectiveDate: adj.effectiveDate,
              deletedAt: adj.deletedAt,
            ),
          )
          .toList(growable: false),
      valuations: _toValuationInputs(),
      todayBizDate: todayBizDate,
      startDate: startDate,
      endDate: endDate,
    );
  }

  /// Derived investment P&L summary for a statistics range (§5.3, §12).
  InvestmentPeriodSummary? investmentPeriodSummary({
    Set<String> ledgerIds = const {},
    Set<String> accountIds = const {},
    String? startDate,
    String? endDate,
  }) {
    final Set<String> targetIds;
    // 与「账户余额变动」一致：显式账户筛选优先；否则按所选账本下本人已绑定账户；
    // 均为空时取全部本人未软删账户（投资理财账户可绑定账本，见 §5.3）。
    if (accountIds.isNotEmpty) {
      targetIds = accountIds;
    } else if (ledgerIds.isNotEmpty) {
      targetIds = <String>{
        for (final lid in ledgerIds)
          for (final b in boundAccountsForLedger(lid)) b.accountId,
      };
    } else {
      targetIds = {for (final a in _accounts) a.id};
    }

    final scopedAccounts = _accounts
        .where((a) => a.deletedAt == null && targetIds.contains(a.id))
        .map(
          (a) => BalanceAccountInput(
            id: a.id,
            accountGroup: a.accountGroup,
            includeInNetWorth: a.includeInNetWorth,
            openingBalanceCent: a.openingBalanceCent,
            openingEffectiveDate: a.openingEffectiveDate,
            archivedAt: a.archivedAt,
            deletedAt: a.deletedAt,
          ),
        )
        .toList(growable: false);

    return AccountBalanceEngine.computeInvestmentPeriodSummary(
      accounts: scopedAccounts,
      transactions: _toBalanceInputs(_allTransactions),
      valuations: _toValuationInputs(),
      todayBizDate: todayBizDate,
      startDate: startDate,
      endDate: endDate,
    );
  }

  /// Filtered transactions for the currently selected ledger and [billViewMode] period.
  List<LocalTransaction> get filteredLedgerTransactions {
    final key = (
      _dataRevision,
      _billViewMode,
      _billSelectedYear,
      _billSelectedMonth,
      _selectedLedgerId,
    );
    if (_filteredTxCacheKey == key && _filteredTxCache != null) {
      return _filteredTxCache!;
    }
    final List<LocalTransaction> computed;
    switch (_billViewMode) {
      case BillViewMode.all:
        computed = _ledgerTransactions;
      case BillViewMode.month:
        final prefix =
            '${_billSelectedYear.toString().padLeft(4, '0')}-${_billSelectedMonth.toString().padLeft(2, '0')}-';
        computed = _ledgerTransactions
            .where((t) => t.bizDate.startsWith(prefix))
            .toList(growable: false);
      case BillViewMode.year:
        final prefix = '${_billSelectedYear.toString().padLeft(4, '0')}-';
        computed = _ledgerTransactions
            .where((t) => t.bizDate.startsWith(prefix))
            .toList(growable: false);
    }
    _filteredTxCacheKey = key;
    _filteredTxCache = computed;
    return computed;
  }

  /// Period summary (`all` / `month` / `year`) using Qianji semantics (§5.4 / §8.3):
  /// - Linked active refunds offset their original expense on the original expense's
  ///   period (even for cross-month refunds).
  /// - Over-refunded surplus (`refunded > original`) counts as income on the original
  ///   expense's period.
  ({int incomeCent, int expenseCent, int balanceCent}) periodSummary(
    Iterable<LocalTransaction> transactions,
  ) {
    final statsByOrig = refundStatsByOriginalId;
    var income = BigInt.zero;
    var expense = BigInt.zero;
    for (final tx in transactions) {
      if (tx.deletedAt != null || tx.scope != 'ledger') continue;
      switch (tx.type) {
        case 'income':
          income += BigInt.from(tx.amountCent);
        case 'expense':
          final refunded = statsByOrig[tx.id]?.refundedCent ?? 0;
          final net = BigInt.from(tx.amountCent) - BigInt.from(refunded);
          if (net > BigInt.zero) {
            expense += net;
          } else if (net < BigInt.zero) {
            income += -net;
          }
        case 'refund':
        case 'transfer':
        default:
          break;
      }
    }
    return (
      incomeCent: AccountBalanceOverflow.checkedCents(income),
      expenseCent: AccountBalanceOverflow.checkedCents(expense),
      balanceCent: AccountBalanceOverflow.checkedCents(income - expense),
    );
  }

  Map<String, CreditCardDerivedMetrics> get creditCardMetricsById {
    final today = todayBizDate;
    final key = (_dataRevision, today);
    if (_creditMetricsCacheKey == key && _creditMetricsCache != null) {
      return _creditMetricsCache!;
    }
    final txEvents = _allTransactions
        .map(
          (t) => CreditCardTxEvent(
            id: t.id,
            type: t.type,
            amountCent: t.amountCent,
            bizDate: t.bizDate,
            bizTime: t.bizTime,
            createdAt: t.createdAt,
            accountId: t.accountId,
            toAccountId: t.toAccountId,
            authorDetached: t.authorDetached,
            accountMasked: t.accountMasked,
            deletedAt: t.deletedAt,
          ),
        )
        .toList(growable: false);
    final adjEvents = _accountAdjustments
        .map(
          (a) => CreditCardAdjEvent(
            id: a.id,
            accountId: a.accountId,
            deltaCent: a.deltaCent,
            effectiveDate: a.effectiveDate,
            createdAt: a.createdAt,
            deletedAt: a.deletedAt,
          ),
        )
        .toList(growable: false);

    final map = <String, CreditCardDerivedMetrics>{};
    for (final acc in _accounts) {
      if (acc.accountGroup != 'credit') continue;
      map[acc.id] = CreditCardEngine.computeMetrics(
        account: _toCreditInput(acc),
        transactions: txEvents,
        adjustments: adjEvents,
        asOfDate: today,
      );
    }
    _creditMetricsCacheKey = key;
    _creditMetricsCache = map;
    return map;
  }

  List<InterestFreeRankingItem> get interestFreeRanking {
    final creditInputs = _accounts
        .where((a) => a.accountGroup == 'credit')
        .map(_toCreditInput)
        .toList(growable: false);
    return CreditCardEngine.rankInterestFreeToday(
      accounts: creditInputs,
      asOfDate: todayBizDate,
    );
  }

  static CreditCardAccountInput _toCreditInput(LocalAccount a) {
    return CreditCardAccountInput(
      id: a.id,
      name: a.name,
      iconKey: a.iconKey,
      openingBalanceCent: a.openingBalanceCent,
      openingEffectiveDate: a.openingEffectiveDate,
      creditLimitCent: a.creditLimitCent,
      statementDay: a.statementDay,
      dueDayRuleType: a.dueDayRuleType,
      dueDayRuleValue: a.dueDayRuleValue,
      statementDayInclusion: a.statementDayInclusion,
      debtBaselineState: a.debtBaselineState,
      baselineStatementDate: a.baselineStatementDate,
      openingBilledDebtCent: a.openingBilledDebtCent,
      archivedAt: a.archivedAt,
      deletedAt: a.deletedAt,
    );
  }

  SavingPlansOverview get savingPlansOverview {
    final today = todayBizDate;
    final key = (_dataRevision, today);
    if (_savingPlansCacheKey == key && _savingPlansCache != null) {
      return _savingPlansCache!;
    }
    final computed = SavingPlanEngine.compute(
      plans: _savingPlans
          .map(
            (p) => SavingPlanInput(
              id: p.id,
              name: p.name,
              icon: p.icon,
              targetAmountCent: p.targetAmountCent,
              accountId: p.accountId,
              startDate: p.startDate,
              endDate: p.endDate,
              status: p.status,
              deletedAt: p.deletedAt,
            ),
          )
          .toList(growable: false),
      allTransactions: _allTransactions,
      todayBizDate: today,
    );
    _savingPlansCacheKey = key;
    _savingPlansCache = computed;
    return computed;
  }

  /// Calendar days since account creation in `Asia/Shanghai` (`docs/design.md` §5.0).
  int get usedDaysCount {
    final created = DateTime.tryParse(_activeSession?.userCreatedAt ?? '');
    if (created == null) return 1;
    final createdSh = CashewClock.nowShanghai(created);
    final todaySh = CashewClock.nowShanghai();
    final createdDay = DateTime.utc(
      createdSh.year,
      createdSh.month,
      createdSh.day,
    );
    final todayDay = DateTime.utc(todaySh.year, todaySh.month, todaySh.day);
    final diff = todayDay.difference(createdDay).inDays;
    return diff < 0 ? 1 : diff + 1;
  }

  /// Oldest sync timestamp & warning across selected scopes (`docs/design.md` §12).
  ({String? oldestSyncedAt, bool hasWarning}) syncFreshnessForLedgers(
    Set<String> ledgerIds,
  ) {
    final targetScopes = <String>{'user', ...ledgerIds};
    final ledgers = {for (final ledger in _ledgers) ledger.id: ledger};
    DateTime? oldest;
    var hasWarning = _lastSyncError != null || pendingAttentionCount > 0;
    for (final cursor in _syncCursors) {
      if (!targetScopes.contains(cursor.scopeKey) ||
          cursor.syncEpoch != _activeSession?.syncEpoch) {
        continue;
      }
      final ledger = ledgers[cursor.scopeKey];
      if (cursor.scopeKey != 'user' &&
          (ledger == null ||
              ledger.membershipEpoch != cursor.membershipEpoch ||
              ledger.contentEpoch != cursor.contentEpoch)) {
        continue;
      }
      final time = DateTime.tryParse(cursor.lastSyncedAt ?? '');
      if (time == null || cursor.lastSyncStatus != 'ok') continue;
      targetScopes.remove(cursor.scopeKey);
      if (oldest == null || time.isBefore(oldest)) oldest = time;
    }
    hasWarning = hasWarning || targetScopes.isNotEmpty;
    return (
      oldestSyncedAt: oldest?.toUtc().toIso8601String(),
      hasWarning: hasWarning,
    );
  }

  LedgerMonthlySummary get selectedLedgerMonthlySummary {
    final ledgerId = selectedLedger?.id ?? '';
    final yearMonth = todayBizDate.substring(0, 7);
    return AccountBalanceEngine.computeLedgerMonthlySummary(
      ledgerId: ledgerId,
      yearMonth: yearMonth,
      transactions: _toBalanceInputs(_allTransactions),
    );
  }

  static List<BalanceTransactionInput> _toBalanceInputs(
    List<LocalTransaction> rows,
  ) {
    return rows
        .map(
          (tx) => BalanceTransactionInput(
            id: tx.id,
            scope: tx.scope,
            ledgerId: tx.ledgerId,
            type: tx.type,
            amountCent: tx.amountCent,
            bizDate: tx.bizDate,
            accountId: tx.accountId,
            toAccountId: tx.toAccountId,
            categoryId: tx.categoryId,
            originalTransactionId: tx.originalTransactionId,
            authorDetached: tx.authorDetached,
            accountMasked: tx.accountMasked,
            deletedAt: tx.deletedAt,
          ),
        )
        .toList(growable: false);
  }

  Future<void> initialize() async {
    _isInitializing = true;
    notifyListeners();
    try {
      _themePreference = await preferencesRepository.getThemeMode();
      _billViewMode = await preferencesRepository.getBillViewMode();
      _privacyMasked = await preferencesRepository.getPrivacyMasked();
      for (final g in const ['credit', 'fund', 'investment', 'archived']) {
        _assetGroupCollapsed[g] = await preferencesRepository
            .getAssetGroupCollapsed(g);
      }
      _lastServerUrl = (await preferencesRepository.getLastServerUrl()) ?? '';
      _activeSession = await sessionRepository.getActiveSession();

      if (_activeSession != null) {
        await _reloadLocalLedgerState();
      }
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> setBillViewPeriod({
    required BillViewMode mode,
    int? year,
    int? month,
  }) async {
    _billViewMode = mode;
    if (year != null) _billSelectedYear = year;
    if (month != null) _billSelectedMonth = month;
    notifyListeners();
    await preferencesRepository.setBillViewMode(mode);
  }

  Future<void> togglePrivacyMasked() async {
    _privacyMasked = !_privacyMasked;
    notifyListeners();
    await preferencesRepository.setPrivacyMasked(_privacyMasked);
  }

  Future<void> toggleAssetGroupCollapsed(String groupKey) async {
    final next = !(_assetGroupCollapsed[groupKey] ?? false);
    _assetGroupCollapsed[groupKey] = next;
    notifyListeners();
    await preferencesRepository.setAssetGroupCollapsed(groupKey, next);
  }

  Future<void> setThemePreference(AppThemePreference preference) async {
    _themePreference = preference;
    notifyListeners();
    await preferencesRepository.setThemeMode(preference);
  }

  /// Calls `GET /api/v1/meta`, verifies protocol & client compatibility, and
  /// unlocks login/registration only when the check passes.
  Future<bool> testServerConnection(String rawUrl) async {
    final gen = ++_connectionTestGen;
    _isTestingConnection = true;
    _connectionError = null;
    _connectionCompatibilityIssue = null;
    _authError = null;
    _verifiedMeta = null;
    _verifiedServerUrl = null;
    notifyListeners();

    try {
      final normalized = CashewApiClient.normalizeBaseUrl(rawUrl);
      final meta = await apiClient.testConnection(normalized);
      if (gen != _connectionTestGen) return false;
      _verifiedServerUrl = normalized;
      _verifiedMeta = meta;
      _lastServerUrl = normalized;
      await preferencesRepository.setLastServerUrl(normalized);
      return true;
    } on CashewApiException catch (e) {
      if (gen != _connectionTestGen) return false;
      _connectionError = e.message;
      _connectionCompatibilityIssue = e.compatibilityIssue;
      return false;
    } catch (e) {
      if (gen != _connectionTestGen) return false;
      _connectionError = '连接测试失败：$e';
      return false;
    } finally {
      if (gen == _connectionTestGen) {
        _isTestingConnection = false;
        notifyListeners();
      }
    }
  }

  void clearConnectionVerification() {
    _connectionTestGen++;
    if (_verifiedMeta != null ||
        _connectionError != null ||
        _isTestingConnection) {
      _isTestingConnection = false;
      _verifiedMeta = null;
      _verifiedServerUrl = null;
      _connectionError = null;
      _connectionCompatibilityIssue = null;
      _authError = null;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String nickname,
    String? inviteCode,
  }) async {
    final serverUrl = _verifiedServerUrl;
    final meta = _verifiedMeta;
    if (serverUrl == null || meta == null) {
      _authError = '请先完成服务器连接测试';
      notifyListeners();
      return false;
    }

    final trimmedEmail = email.trim();
    final trimmedNickname = nickname.trim();
    final trimmedInvite = inviteCode?.trim();

    if (trimmedEmail.isEmpty || password.isEmpty || trimmedNickname.isEmpty) {
      _authError = '请完整填写邮箱、密码和昵称';
      notifyListeners();
      return false;
    }
    if (!meta.openRegistration &&
        (trimmedInvite == null || trimmedInvite.isEmpty)) {
      _authError = '当前服务器需要邀请码才能注册';
      notifyListeners();
      return false;
    }

    _isSubmittingAuth = true;
    _authError = null;
    notifyListeners();

    try {
      final res = await apiClient.register(
        serverUrl,
        RegisterRequest(
          email: trimmedEmail,
          password: password,
          nickname: trimmedNickname,
          inviteCode: (trimmedInvite == null || trimmedInvite.isEmpty)
              ? null
              : trimmedInvite,
        ),
      );
      if (res.instanceId != meta.instanceId) {
        throw const CashewApiException(
          kind: CashewApiErrorKind.invalidPayload,
          message: '服务器实例标识不一致，请重新测试连接',
        );
      }

      await _bootstrapAndPersistSession(
        serverUrl: serverUrl,
        meta: meta,
        accessToken: res.accessToken,
        refreshToken: res.refreshToken,
        syncEpoch: res.syncEpoch,
        authEpoch: res.authEpoch,
        user: res.user,
        fallbackInitialLedger: res.initialLedger,
      );
      return true;
    } on CashewApiException catch (e) {
      _authError = e.message;
      return false;
    } catch (e) {
      _authError = '注册失败：$e';
      return false;
    } finally {
      _isSubmittingAuth = false;
      notifyListeners();
    }
  }

  Future<bool> login({required String email, required String password}) async {
    final serverUrl = _verifiedServerUrl;
    final meta = _verifiedMeta;
    if (serverUrl == null || meta == null) {
      _authError = '请先完成服务器连接测试';
      notifyListeners();
      return false;
    }

    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || password.isEmpty) {
      _authError = '请输入邮箱和密码';
      notifyListeners();
      return false;
    }

    _isSubmittingAuth = true;
    _authError = null;
    notifyListeners();

    try {
      final res = await apiClient.login(
        serverUrl,
        LoginRequest(email: trimmedEmail, password: password),
      );
      if (res.instanceId != meta.instanceId) {
        throw const CashewApiException(
          kind: CashewApiErrorKind.invalidPayload,
          message: '服务器实例标识不一致，请重新测试连接',
        );
      }

      await _bootstrapAndPersistSession(
        serverUrl: serverUrl,
        meta: meta,
        accessToken: res.accessToken,
        refreshToken: res.refreshToken,
        syncEpoch: res.syncEpoch,
        authEpoch: res.authEpoch,
        user: res.user,
      );
      return true;
    } on CashewApiException catch (e) {
      _authError = e.message;
      return false;
    } catch (e) {
      _authError = '登录失败：$e';
      return false;
    } finally {
      _isSubmittingAuth = false;
      notifyListeners();
    }
  }

  Future<void> _bootstrapAndPersistSession({
    required String serverUrl,
    required MetaResponse meta,
    required String accessToken,
    required String refreshToken,
    required String syncEpoch,
    required String authEpoch,
    required UserProfileDto user,
    LedgerSummaryDto? fallbackInitialLedger,
  }) async {
    var ledgers = await apiClient.fetchLedgers(serverUrl, accessToken);
    if (ledgers.isEmpty && fallbackInitialLedger != null) {
      ledgers = [fallbackInitialLedger];
    }

    final categoriesByLedger = <String, List<CategoryDto>>{};
    for (final summary in ledgers) {
      final cats = await apiClient.fetchCategories(
        serverUrl,
        accessToken,
        summary.ledger.id,
      );
      categoriesByLedger[summary.ledger.id] = cats;
    }

    await sessionRepository.saveAuthenticatedBootstrap(
      session: PersistedSessionInput(
        instanceId: meta.instanceId,
        userId: user.id,
        serverUrl: serverUrl,
        email: user.email,
        nickname: user.nickname,
        isAdmin: user.isAdmin,
        userCreatedAt: user.createdAt,
        syncEpoch: syncEpoch,
        authEpoch: authEpoch,
        protocolVersion: meta.protocolVersion,
        minimumClientVersion: meta.minimumClientVersion,
        accessToken: accessToken,
        refreshToken: refreshToken,
      ),
      ledgers: ledgers,
      categoriesByLedger: categoriesByLedger,
    );

    if (ledgers.isNotEmpty) {
      final initial = ledgers.firstWhere(
        (l) => l.ledger.isInitial,
        orElse: () => ledgers.first,
      );
      await preferencesRepository.setSelectedLedgerId(initial.ledger.id);
    }

    try {
      final remoteAccounts = await apiClient.fetchAccounts(
        serverUrl,
        accessToken,
      );
      if (remoteAccounts.isNotEmpty) {
        await accountRepository.upsertSyncedAccounts(
          instanceId: meta.instanceId,
          userId: user.id,
          accounts: remoteAccounts,
        );
      }
    } catch (_) {
      // Best-effort initial account fetch; offline / minimal mocks proceed cleanly.
    }

    _activeSession = await sessionRepository.getActiveSession();
    await _reloadLocalLedgerState();
    _lastSyncResult = null;
    _lastSyncError = null;
    _activeServerConnectionStatus = null;
    _isTestingActiveServerConnection = false;
  }

  Future<LocalAccount> createAccountOffline({
    required String accountGroup,
    required String subType,
    required String iconKey,
    required String name,
    String? note,
    required bool includeInNetWorth,
    required int openingBalanceCent,
    String? clientCreatedBizDate,
    int? sort,
    int? creditLimitCent,
    int? statementDay,
    CreditCardDueDayRule? dueDayRule,
    String? statementDayInclusion,
    int? openingBilledDebtCent,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法创建账户',
      );
    }
    final nowDate = CashewClock.todayBizDate();
    final today = clientCreatedBizDate ?? nowDate;
    final created = await accountRepository.createAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: _uuid.v4(),
      mutationId: _uuid.v4(),
      accountGroup: accountGroup,
      subType: subType,
      iconKey: iconKey,
      name: name,
      note: note,
      includeInNetWorth: includeInNetWorth,
      openingBalanceCent: openingBalanceCent,
      clientCreatedBizDate: today,
      sort: sort ?? _accounts.length,
      creditLimitCent: creditLimitCent,
      statementDay: statementDay,
      dueDayRule: dueDayRule,
      statementDayInclusion: statementDayInclusion,
      openingBilledDebtCent: openingBilledDebtCent,
    );
    await _reloadLocalAccounts();
    notifyListeners();
    return created;
  }

  Future<LocalAccount> updateAccountOffline({
    required String accountId,
    required String name,
    required String iconKey,
    String? note,
    required bool includeInNetWorth,
    required int openingBalanceCent,
    String? openingEffectiveDate,
    required int sort,
    int? creditLimitCent,
    int? statementDay,
    CreditCardDueDayRule? dueDayRule,
    String? statementDayInclusion,
    int? openingBilledDebtCent,
    bool updateOpeningSplit = false,
    bool initializationOnly = false,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法编辑账户',
      );
    }
    final today = todayBizDate;
    final updated = await accountRepository.updateAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      mutationId: _uuid.v4(),
      name: name,
      iconKey: iconKey,
      note: note,
      includeInNetWorth: includeInNetWorth,
      openingBalanceCent: openingBalanceCent,
      openingEffectiveDate: openingEffectiveDate,
      sort: sort,
      creditLimitCent: creditLimitCent,
      statementDay: statementDay,
      dueDayRule: dueDayRule,
      statementDayInclusion: statementDayInclusion,
      openingBilledDebtCent: openingBilledDebtCent,
      updateOpeningSplit: updateOpeningSplit,
      initializationOnly: initializationOnly,
      clientBizDateFallback: today,
    );
    await _reloadLocalAccounts();
    notifyListeners();
    return updated;
  }

  /// True when the account already carries active transactions or adjustments.
  /// Both in-memory lists are loaded with `deleted_at IS NULL` (§5.3/§8.2).
  bool hasActiveBookkeepingRecords(String accountId) {
    return _allTransactions.any(
          (t) => t.accountId == accountId || t.toAccountId == accountId,
        ) ||
        _accountAdjustments.any((a) => a.accountId == accountId);
  }

  Future<LocalAccount> archiveAccountOffline(String accountId) async {
    final session = _activeSession;
    if (session == null) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法归档账户',
      );
    }
    final archived = await accountRepository.archiveAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      mutationId: _uuid.v4(),
    );
    await _reloadLocalAccounts();
    notifyListeners();
    return archived;
  }

  Future<LocalAccount> restoreAccountOffline(String accountId) async {
    final session = _activeSession;
    if (session == null) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法恢复账户',
      );
    }
    final restored = await accountRepository.restoreAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      mutationId: _uuid.v4(),
    );
    await _reloadLocalAccounts();
    notifyListeners();
    return restored;
  }

  Future<LocalAccount> deleteAccountOffline(
    String accountId, {
    bool hasReferences = false,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法删除账户',
      );
    }
    final deleted = await accountRepository.deleteAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      mutationId: _uuid.v4(),
      hasReferences: hasReferences,
    );
    await _reloadLocalAccounts();
    notifyListeners();
    return deleted;
  }

  Future<LocalTransaction> createLedgerTransactionOffline({
    required String type,
    required int amountCent,
    required String accountId,
    required String categoryId,
    required String bizDate,
    String? bizTime,
    String? note,
    String? ledgerId,
    String? savingPlanId,
    String source = 'manual',
    String? importSourceId,
  }) async {
    final session = _activeSession;
    final targetLedgerId = ledgerId ?? selectedLedger?.id;
    if (session == null || targetLedgerId == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录或无可用账本',
      );
    }
    final created = await transactionRepository.createLedgerTransactionOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: _uuid.v4(),
      mutationId: _uuid.v4(),
      ledgerId: targetLedgerId,
      type: type,
      amountCent: amountCent,
      accountId: accountId,
      categoryId: categoryId,
      bizDate: bizDate,
      bizTime: bizTime,
      note: note,
      savingPlanId: savingPlanId,
      source: source,
      importSourceId: importSourceId,
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return created;
  }

  Future<LocalTransaction> createPersonalTransferOffline({
    required int amountCent,
    required String fromAccountId,
    required String toAccountId,
    String? ledgerId,
    String? savingPlanId,
    required String bizDate,
    String? bizTime,
    String? note,
    String source = 'manual',
    String? importSourceId,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法创建转账',
      );
    }
    final created = await transactionRepository.createPersonalTransferOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: _uuid.v4(),
      mutationId: _uuid.v4(),
      amountCent: amountCent,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      ledgerId: ledgerId,
      savingPlanId: savingPlanId,
      bizDate: bizDate,
      bizTime: bizTime,
      note: note,
      source: source,
      importSourceId: importSourceId,
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return created;
  }

  Future<LocalTransaction> createLedgerTransferOffline({
    required String ledgerId,
    required int amountCent,
    required String fromAccountId,
    required String toAccountId,
    required String bizDate,
    String? bizTime,
    String? note,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法创建转账',
      );
    }
    final created = await transactionRepository.createLedgerTransferOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: _uuid.v4(),
      mutationId: _uuid.v4(),
      ledgerId: ledgerId,
      amountCent: amountCent,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      bizDate: bizDate,
      bizTime: bizTime,
      note: note,
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return created;
  }

  Future<List<LocalLedgerBoundAccount>> refreshLedgerBoundAccounts(
    String ledgerId,
  ) async {
    final session = _activeSession;
    if (session == null) return const [];
    final resp = await _runAuthenticatedCall(
      (token) => apiClient.listLedgerBoundAccounts(
        session.serverUrl,
        token,
        ledgerId,
      ),
    );
    await _persistLedgerBoundAccounts(
      session: _activeSession ?? session,
      ledgerId: ledgerId,
      ledgerVersion: resp.ledgerVersion,
      accounts: resp.accounts,
    );
    return boundAccountsForLedger(ledgerId);
  }

  Future<void> bindAccountToLedger({
    required String ledgerId,
    required String accountId,
  }) => _changeLedgerAccountBinding(
    ledgerId: ledgerId,
    accountId: accountId,
    bind: true,
  );

  Future<void> unbindAccountFromLedger({
    required String ledgerId,
    required String accountId,
  }) => _changeLedgerAccountBinding(
    ledgerId: ledgerId,
    accountId: accountId,
    bind: false,
  );

  Future<void> _changeLedgerAccountBinding({
    required String ledgerId,
    required String accountId,
    required bool bind,
  }) async {
    final session = _requireSession();
    final commandId = _uuid.v4();
    for (var attempt = 0; attempt < 2; attempt++) {
      final ledger = _ledgers.where((l) => l.id == ledgerId).firstOrNull;
      if (ledger == null) {
        throw const TransactionStorageException(
          errorCode: 'RESOURCE_NOT_FOUND',
          message: '账本不存在',
        );
      }
      try {
        final resp = bind
            ? await _runAuthenticatedCall(
                (token) => apiClient.bindLedgerAccount(
                  session.serverUrl,
                  token,
                  ledgerId,
                  BindLedgerAccountCommandRequest(
                    commandId: commandId,
                    syncEpoch: session.syncEpoch,
                    membershipEpoch: ledger.membershipEpoch,
                    expectedLedgerVersion: ledger.ledgerVersion,
                    accountId: accountId,
                  ),
                ),
              )
            : await _runAuthenticatedCall(
                (token) => apiClient.unbindLedgerAccount(
                  session.serverUrl,
                  token,
                  ledgerId,
                  accountId,
                  UnbindLedgerAccountCommandRequest(
                    commandId: commandId,
                    syncEpoch: session.syncEpoch,
                    membershipEpoch: ledger.membershipEpoch,
                    expectedLedgerVersion: ledger.ledgerVersion,
                  ),
                ),
              );
        await _persistLedgerBoundAccounts(
          session: _activeSession ?? session,
          ledgerId: ledgerId,
          ledgerVersion: resp.ledger.ledgerVersion,
          updatedAt: resp.ledger.updatedAt,
          accounts: resp.accounts,
        );
        return;
      } on CashewApiException catch (e) {
        // A rejected version check has no side effects. Refresh the same
        // membership's account list and retry once; never retry epoch errors.
        if (e.errorResponse?.errorCode !=
                CashewErrorCode.ledgerVersionMismatch ||
            attempt != 0) {
          rethrow;
        }
        await refreshLedgerBoundAccounts(ledgerId);
      }
    }
  }

  Future<void> _persistLedgerBoundAccounts({
    required ServerSession session,
    required String ledgerId,
    required String ledgerVersion,
    required List<LedgerBoundAccountDto> accounts,
    String? updatedAt,
  }) async {
    await database.transaction(() async {
      await (database.update(database.localLedgers)..where(
            (t) =>
                t.instanceId.equals(session.instanceId) &
                t.userId.equals(session.userId) &
                t.id.equals(ledgerId),
          ))
          .write(
            LocalLedgersCompanion(
              ledgerVersion: Value(ledgerVersion),
              updatedAt: updatedAt == null
                  ? const Value.absent()
                  : Value(updatedAt),
            ),
          );
      await _replaceLocalBoundAccounts(
        instanceId: session.instanceId,
        userId: session.userId,
        ledgerId: ledgerId,
        accounts: accounts,
      );
    });
    await _reloadLocalLedgerState();
    notifyListeners();
  }

  Future<void> _replaceLocalBoundAccounts({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required List<LedgerBoundAccountDto> accounts,
  }) async {
    await database.transaction(() async {
      await (database.delete(database.localLedgerBoundAccounts)..where(
            (t) =>
                t.instanceId.equals(instanceId) &
                t.userId.equals(userId) &
                t.ledgerId.equals(ledgerId),
          ))
          .go();
      for (final dto in accounts) {
        await database
            .into(database.localLedgerBoundAccounts)
            .insertOnConflictUpdate(
              LocalLedgerBoundAccountsCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                ledgerId: dto.ledgerId,
                accountId: dto.accountId,
                ownerUserId: dto.ownerUserId,
                ownerNickname: dto.ownerNickname,
                boundByUserId: dto.boundByUserId,
                accountGroup: dto.accountGroup,
                subType: dto.subType,
                iconKey: dto.iconKey,
                name: dto.name,
                note: Value(dto.note),
                currentBalanceCent: Value(dto.currentBalanceCent),
                creditLimitCent: Value(dto.creditLimitCent),
                archivedAt: Value(dto.archivedAt),
                createdAt: dto.createdAt,
              ),
            );
      }
    });
  }

  Future<LocalTransaction> createRefundOffline({
    required String originalTransactionId,
    required int amountCent,
    required String accountId,
    required String bizDate,
    String? bizTime,
    String? note,
    String? ledgerId,
  }) async {
    final session = _activeSession;
    final targetLedgerId = ledgerId ?? selectedLedger?.id;
    if (session == null || targetLedgerId == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录或无可用账本',
      );
    }
    final created = await transactionRepository.createRefundOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: _uuid.v4(),
      mutationId: _uuid.v4(),
      ledgerId: targetLedgerId,
      originalTransactionId: originalTransactionId,
      amountCent: amountCent,
      accountId: accountId,
      bizDate: bizDate,
      bizTime: bizTime,
      note: note,
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return created;
  }

  Future<LocalTransaction> updateTransactionOffline({
    required String transactionId,
    String? type,
    required int amountCent,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? originalTransactionId,
    String? ledgerId,
    bool clearLedgerId = false,
    String? savingPlanId,
    bool clearSavingPlanId = false,
    required String bizDate,
    String? bizTime,
    String? note,
  }) async {
    final session = _activeSession;
    if (session == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法编辑流水',
      );
    }
    final updated = await transactionRepository.updateTransactionOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: transactionId,
      mutationId: _uuid.v4(),
      type: type,
      amountCent: amountCent,
      accountId: accountId,
      toAccountId: toAccountId,
      categoryId: categoryId,
      originalTransactionId: originalTransactionId,
      ledgerId: ledgerId,
      clearLedgerId: clearLedgerId,
      savingPlanId: savingPlanId,
      clearSavingPlanId: clearSavingPlanId,
      bizDate: bizDate,
      bizTime: bizTime,
      note: note,
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return updated;
  }

  Future<LocalTransaction> softDeleteTransactionOffline(
    String transactionId,
  ) async {
    final session = _activeSession;
    if (session == null) {
      throw const TransactionStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '未登录无法删除流水',
      );
    }
    final deleted = await transactionRepository.softDeleteTransactionOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      transactionId: transactionId,
      mutationId: _uuid.v4(),
    );
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
    return deleted;
  }

  Future<SyncResult> syncNow() {
    if (_loggingOut || !isAuthenticated) {
      return Future.value(
        const SyncResult(succeeded: false, phase: SyncPhase.authRequired),
      );
    }
    // Publish before notifying listeners so even reentrant requests join this round.
    return _runningSync ??= Future.microtask(_syncOnce);
  }

  Future<SyncResult> _syncOnce() async {
    _lastSyncError = null;
    notifyListeners();

    try {
      final result = await syncEngine.syncNow();
      // Handshake may have refreshed both tokens or the synchronization epoch.
      _activeSession = await sessionRepository.getActiveSession();
      _lastSyncResult = result;
      _lastSyncError = result.succeeded ? null : result.errorMessage;
      if (result.phase == SyncPhase.authRequired) {
        _authError = '登录已失效，请重新登录。未同步草稿已保留。';
      }
      await _reloadLocalLedgerState();
      return result;
    } on CashewApiException catch (e) {
      _lastSyncError = e.message;
      final res = SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: e.message,
        errorCode: e.errorResponse?.errorCode,
        compatibilityIssue: e.compatibilityIssue,
      );
      _lastSyncResult = res;
      return res;
    } catch (e) {
      _lastSyncError = '同步失败：$e';
      final res = SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: _lastSyncError,
      );
      _lastSyncResult = res;
      return res;
    } finally {
      _runningSync = null;
      notifyListeners();
    }
  }

  Future<void> selectLedger(String ledgerId) async {
    final session = _activeSession;
    if (session == null) return;
    final gen = ++_selectLedgerGen;
    _selectedLedgerId = ledgerId;
    await preferencesRepository.setSelectedLedgerId(ledgerId);
    if (gen != _selectLedgerGen) return;
    final cats = await sessionRepository.listCategoriesForLedger(
      session.instanceId,
      session.userId,
      ledgerId,
    );
    if (gen != _selectLedgerGen) return;
    _categories = cats;
    await _reloadLocalTransactions();
    if (gen != _selectLedgerGen) return;
    notifyListeners();
  }

  /// Updates persisted `ledger_version` locally after an online invite/member command.
  Future<void> persistLedgerVersion(
    String ledgerId,
    String ledgerVersion,
  ) async {
    final session = _activeSession;
    if (session == null) return;
    await (database.update(database.localLedgers)..where(
          (t) =>
              t.instanceId.equals(session.instanceId) &
              t.userId.equals(session.userId) &
              t.id.equals(ledgerId),
        ))
        .write(LocalLedgersCompanion(ledgerVersion: Value(ledgerVersion)));
    await _reloadLocalLedgerState();
    notifyListeners();
  }

  /// `POST /api/v1/ledgers/{id}/leave` — member leaves shared ledger cleanly.
  Future<LedgerExitSummary> leaveLedgerCommand({
    required String ledgerId,
    String? commandId,
  }) async {
    final session = _requireSession();
    final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
    final summary = await _runAuthenticatedCall(
      (token) => apiClient.leaveLedger(
        session.serverUrl,
        token,
        ledgerId,
        StandardLedgerCommandBase(
          commandId: commandId ?? _uuid.v4(),
          syncEpoch: session.syncEpoch,
          membershipEpoch: ledger.membershipEpoch,
          expectedLedgerVersion: ledger.ledgerVersion,
        ),
      ),
    );
    await syncNow();
    return summary;
  }

  /// `POST /api/v1/ledgers/{id}/members/{uid}/remove` — owner removes a member.
  Future<LedgerExitSummary> removeLedgerMemberCommand({
    required String ledgerId,
    required String targetUserId,
    String? commandId,
  }) async {
    final session = _requireSession();
    final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
    final summary = await _runAuthenticatedCall(
      (token) => apiClient.removeLedgerMember(
        session.serverUrl,
        token,
        ledgerId,
        targetUserId,
        StandardLedgerCommandBase(
          commandId: commandId ?? _uuid.v4(),
          syncEpoch: session.syncEpoch,
          membershipEpoch: ledger.membershipEpoch,
          expectedLedgerVersion: ledger.ledgerVersion,
        ),
      ),
    );
    if (summary.ledgerVersion != null) {
      await persistLedgerVersion(ledgerId, summary.ledgerVersion!);
    }
    await syncNow();
    return summary;
  }

  /// `POST /api/v1/ledgers/{id}/transfer-ownership` — owner transfers ownership.
  Future<LedgerCommandResponse> transferLedgerOwnershipCommand({
    required String ledgerId,
    required String newOwnerUserId,
    String? commandId,
  }) async {
    final session = _requireSession();
    final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
    final resp = await _runAuthenticatedCall(
      (token) => apiClient.transferLedgerOwnership(
        session.serverUrl,
        token,
        ledgerId,
        newOwnerUserId,
        StandardLedgerCommandBase(
          commandId: commandId ?? _uuid.v4(),
          syncEpoch: session.syncEpoch,
          membershipEpoch: ledger.membershipEpoch,
          expectedLedgerVersion: ledger.ledgerVersion,
        ),
      ),
    );
    await _persistLedgerCommand(resp);
    await _reloadLocalLedgerState();
    notifyListeners();
    return resp;
  }

  /// `POST /api/v1/ledgers/{id}/delete` — owner deletes a non-initial ledger.
  Future<LedgerExitSummary> deleteLedgerCommand({
    required String ledgerId,
    String? commandId,
  }) async {
    final session = _requireSession();
    final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
    final summary = await _runAuthenticatedCall(
      (token) => apiClient.deleteLedger(
        session.serverUrl,
        token,
        ledgerId,
        DestructiveLedgerCommandRequest(
          commandId: commandId ?? _uuid.v4(),
          syncEpoch: session.syncEpoch,
          membershipEpoch: ledger.membershipEpoch,
          expectedLedgerVersion: ledger.ledgerVersion,
          contentEpoch: ledger.contentEpoch,
        ),
      ),
    );
    await syncNow();
    return summary;
  }

  /// `POST /api/v1/ledgers` — creates a ledger online with server-seeded preset
  /// categories, then persists the returned summary + categories locally.
  /// Retries with the SAME `command_id` on transient network failures (Command Class 1).
  Future<LedgerCommandResponse> createLedgerCommand({
    required String name,
    required String ledgerType,
    required String coverKey,
    String? commandId,
  }) async {
    final session = _requireSession();
    final effectiveCommandId = commandId ?? _uuid.v4();
    CashewApiException? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _runAuthenticatedCall(
          (token) => apiClient.createLedger(
            session.serverUrl,
            token,
            CreateLedgerCommandRequest(
              instanceId: session.instanceId,
              syncEpoch: session.syncEpoch,
              commandId: effectiveCommandId,
              name: name,
              ledgerType: ledgerType,
              coverKey: coverKey,
            ),
          ),
        );
        await _persistLedgerCommand(response);
        await _refreshLedgerMetadataBestEffort();
        await _reloadLocalLedgerState();
        notifyListeners();
        return response;
      } on CashewApiException catch (e) {
        final code = e.errorResponse?.errorCode;
        final transient =
            e.kind == CashewApiErrorKind.networkUnreachable ||
            code == CashewErrorCode.lockTimeout ||
            code == CashewErrorCode.serviceUnavailable;
        if (!transient || attempt == 1) rethrow;
        lastError = e;
      }
    }
    throw lastError!;
  }

  /// `PATCH /api/v1/ledgers/{id}` — owner edits name/cover/type. Type edits NEVER
  /// reseed categories (server contract). On `LEDGER_VERSION_MISMATCH` refreshes
  /// local metadata and retries ONCE with the same `command_id`.
  Future<LedgerCommandResponse> updateLedgerCommand({
    required String ledgerId,
    String? name,
    String? coverKey,
    String? ledgerType,
    String? commandId,
  }) async {
    final session = _requireSession();
    final effectiveCommandId = commandId ?? _uuid.v4();
    for (var attempt = 0; attempt < 2; attempt++) {
      final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
      try {
        final response = await _runAuthenticatedCall(
          (token) => apiClient.updateLedger(
            session.serverUrl,
            token,
            ledgerId,
            UpdateLedgerCommandRequest(
              commandId: effectiveCommandId,
              syncEpoch: session.syncEpoch,
              membershipEpoch: ledger.membershipEpoch,
              expectedLedgerVersion: ledger.ledgerVersion,
              name: name,
              coverKey: coverKey,
              ledgerType: ledgerType,
            ),
          ),
        );
        await _persistLedgerCommand(response);
        await _refreshLedgerMetadataBestEffort();
        await _reloadLocalLedgerState();
        notifyListeners();
        return response;
      } on CashewApiException catch (e) {
        final code = e.errorResponse?.errorCode;
        if (code == CashewErrorCode.ledgerVersionMismatch && attempt == 0) {
          await _refreshLedgerMetadataBestEffort();
          continue;
        }
        rethrow;
      }
    }
    throw StateError('unreachable');
  }

  /// `POST /api/v1/ledgers/{id}/hide` — toggles personal `hidden_at`. Does NOT
  /// touch balances or other members; bumps `ledger_version` server-side only.
  Future<LedgerCommandResponse> setLedgerHidden({
    required String ledgerId,
    required bool hidden,
    String? commandId,
  }) async {
    final session = _requireSession();
    final effectiveCommandId = commandId ?? _uuid.v4();
    for (var attempt = 0; attempt < 2; attempt++) {
      final ledger = _ledgers.firstWhere((l) => l.id == ledgerId);
      try {
        final response = await _runAuthenticatedCall(
          (token) => apiClient.setLedgerHidden(
            session.serverUrl,
            token,
            ledgerId,
            HideLedgerCommandRequest(
              commandId: effectiveCommandId,
              syncEpoch: session.syncEpoch,
              membershipEpoch: ledger.membershipEpoch,
              expectedLedgerVersion: ledger.ledgerVersion,
              hidden: hidden,
            ),
          ),
        );
        await _persistLedgerCommand(response);
        await _refreshLedgerMetadataBestEffort();
        await _reloadLocalLedgerState();
        notifyListeners();
        return response;
      } on CashewApiException catch (e) {
        final code = e.errorResponse?.errorCode;
        if (code == CashewErrorCode.ledgerVersionMismatch && attempt == 0) {
          await _refreshLedgerMetadataBestEffort();
          continue;
        }
        rethrow;
      }
    }
    throw StateError('unreachable');
  }

  /// `POST /api/v1/ledgers/join` — joins a shared ledger via invite code,
  /// then bootstraps its categories locally.
  Future<LedgerCommandResponse> joinLedgerByInvite({
    required String inviteCode,
    String? commandId,
  }) async {
    final session = _requireSession();
    final response = await _runAuthenticatedCall(
      (token) => apiClient.joinLedger(
        session.serverUrl,
        token,
        JoinLedgerCommandRequest(
          syncEpoch: session.syncEpoch,
          commandId: commandId ?? _uuid.v4(),
          inviteCode: inviteCode.trim(),
        ),
      ),
    );
    await _persistLedgerCommand(response);
    try {
      final cats = await _runAuthenticatedCall(
        (token) => apiClient.fetchCategories(
          session.serverUrl,
          token,
          response.ledger.id,
        ),
      );
      await categoryRepository.upsertSyncedCategories(
        instanceId: session.instanceId,
        userId: session.userId,
        categories: cats,
      );
    } catch (_) {
      // Best-effort; the sync round will deliver categories authoritatively.
    }
    await _reloadLocalLedgerState();
    notifyListeners();
    return response;
  }

  ServerSession _requireSession() {
    final session = _activeSession;
    if (session == null) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.httpError,
        statusCode: 401,
        message: '未登录',
      );
    }
    return session;
  }

  /// Persists a ledger command response (ledger + own membership) into
  /// `local_ledgers` so subsequent commands carry fresh epochs/versions.
  Future<void> _persistLedgerCommand(LedgerCommandResponse response) async {
    final session = _requireSession();
    final ledger = response.ledger;
    final membership = response.membership;
    await sessionRepository.saveAuthenticatedBootstrap(
      session: PersistedSessionInput(
        instanceId: session.instanceId,
        userId: session.userId,
        serverUrl: session.serverUrl,
        email: session.email,
        nickname: session.nickname,
        isAdmin: session.isAdmin,
        userCreatedAt: session.userCreatedAt,
        syncEpoch: session.syncEpoch,
        authEpoch: session.authEpoch,
        protocolVersion: session.protocolVersion,
        minimumClientVersion: session.minimumClientVersion,
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      ),
      ledgers: [LedgerSummaryDto(ledger: ledger, membership: membership)],
      categoriesByLedger: const {},
    );
  }

  /// Best-effort refresh of ledger metadata (name/type/cover/versions) from
  /// `GET /api/v1/ledgers`; the handshake manifest lacks these fields, so this
  /// keeps remote edits (from other devices) visible locally. Offline-safe.
  Future<void> _refreshLedgerMetadataBestEffort() async {
    final session = _activeSession;
    if (session == null) return;
    try {
      final summaries = await apiClient.fetchLedgers(
        session.serverUrl,
        session.accessToken,
      );
      if (summaries.isEmpty) return;
      final categoriesByLedger = <String, List<CategoryDto>>{};
      for (final summary in summaries) {
        try {
          categoriesByLedger[summary.ledger.id] = await apiClient
              .fetchCategories(
                session.serverUrl,
                session.accessToken,
                summary.ledger.id,
              );
        } catch (_) {
          // Keep partial refresh; categories arrive via sync round.
        }
      }
      await sessionRepository.saveAuthenticatedBootstrap(
        session: PersistedSessionInput(
          instanceId: session.instanceId,
          userId: session.userId,
          serverUrl: session.serverUrl,
          email: session.email,
          nickname: session.nickname,
          isAdmin: session.isAdmin,
          userCreatedAt: session.userCreatedAt,
          syncEpoch: session.syncEpoch,
          authEpoch: session.authEpoch,
          protocolVersion: session.protocolVersion,
          minimumClientVersion: session.minimumClientVersion,
          accessToken: session.accessToken,
          refreshToken: session.refreshToken,
        ),
        ledgers: summaries,
        categoriesByLedger: categoriesByLedger,
      );
    } catch (_) {
      // Offline / partial mock servers proceed cleanly with local state.
    }
  }

  /// Lists all non-deleted categories for [ledgerId] directly from local SQLite
  /// (useful when managing categories of a non-selected ledger from Ledger Detail).
  Future<List<LocalCategory>> loadCategoriesForLedger(String ledgerId) async {
    final session = _activeSession;
    if (session == null) return const [];
    return sessionRepository.listCategoriesForLedger(
      session.instanceId,
      session.userId,
      ledgerId,
    );
  }

  /// Owner-only offline category create with atomic outbox enqueueing.
  Future<LocalCategory> createCategoryOffline({
    required String ledgerId,
    required String kind,
    required String name,
    required String icon,
    String? parentId,
    int sort = 0,
  }) async {
    final session = _requireSession();
    final created = await categoryRepository.createCategoryOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      ledgerId: ledgerId,
      categoryId: _uuid.v4(),
      mutationId: _uuid.v4(),
      kind: kind,
      name: name,
      icon: icon,
      parentId: parentId,
      sort: sort,
    );
    await _reloadCategoriesForSelected();
    notifyListeners();
    return created;
  }

  /// Owner-only offline category update (name/icon/sort/reparent).
  Future<LocalCategory> updateCategoryOffline({
    required String ledgerId,
    required String categoryId,
    required String name,
    required String icon,
    required int sort,
    bool clearParent = false,
    String? parentId,
  }) async {
    final session = _requireSession();
    final updated = await categoryRepository.updateCategoryOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      ledgerId: ledgerId,
      categoryId: categoryId,
      mutationId: _uuid.v4(),
      name: name,
      icon: icon,
      sort: sort,
      clearParent: clearParent,
      parentId: parentId,
    );
    await _reloadCategoriesForSelected();
    notifyListeners();
    return updated;
  }

  /// Owner-only offline category archive: cascades children + pauses own tasks.
  Future<CategoryArchiveOutcome> archiveCategoryOffline({
    required String ledgerId,
    required String categoryId,
  }) async {
    final session = _requireSession();
    final outcome = await categoryRepository.archiveCategoryOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      ledgerId: ledgerId,
      categoryId: categoryId,
      mutationId: _uuid.v4(),
    );
    await _reloadCategoriesForSelected();
    notifyListeners();
    return outcome;
  }

  /// Owner-only offline category soft-delete (unreferenced only).
  Future<LocalCategory> deleteCategoryOffline({
    required String ledgerId,
    required String categoryId,
  }) async {
    final session = _requireSession();
    final deleted = await categoryRepository.deleteCategoryOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      ledgerId: ledgerId,
      categoryId: categoryId,
      mutationId: _uuid.v4(),
    );
    await _reloadCategoriesForSelected();
    notifyListeners();
    return deleted;
  }

  Future<void> _reloadCategoriesForSelected() async {
    final session = _activeSession;
    if (session == null) {
      _categories = const [];
      _allCategories = const [];
      return;
    }
    _allCategories =
        await (database.select(database.localCategories)
              ..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sort)]))
            .get();
    final ledgerId = _selectedLedgerId;
    if (ledgerId == null) {
      _categories = const [];
    } else {
      _categories = await sessionRepository.listCategoriesForLedger(
        session.instanceId,
        session.userId,
        ledgerId,
      );
    }
    await _reloadSavingPlansAndExtras();
    _pendingOutboxCount =
        (await transactionRepository.outbox.listActiveMutations(
          session.instanceId,
          session.userId,
        )).length;
    _bumpDataRevision();
  }

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    notifyListeners();
    try {
      await _runningSync;
      await _clearSession();
      _lastSyncResult = null;
      _lastSyncError = null;
      _activeServerConnectionStatus = null;
      _isTestingActiveServerConnection = false;
    } finally {
      _loggingOut = false;
      notifyListeners();
    }
  }

  Future<void> _clearSession() async {
    final session = _activeSession;
    if (session == null) return;
    try {
      await apiClient.logout(
        session.serverUrl,
        accessToken: session.accessToken,
        request: LogoutRequest(refreshToken: session.refreshToken),
      );
    } catch (_) {
      // Best-effort remote revoke; always clear local session cleanly.
    }
    await sessionRepository.clearSession(session.instanceId, session.userId);
    _activeSession = null;
    _activeServerConnectionStatus = null;
    _isTestingActiveServerConnection = false;
    _savingPlans = const [];
    _recurringTasks = const [];
    _syncCursors = const [];
    _allCategories = const [];
    _accountAdjustments = const [];
    _ledgers = const [];
    _categories = const [];
    _accounts = const [];
    _boundAccountsByLedger = const {};
    _allTransactions = const [];
    _ledgerTransactions = const [];
    _openConflictDrafts = const [];
    _networkFailedOutbox = const [];
    _pendingOutboxCount = 0;
    _pendingLedgerCommands.clear();
    _authError = null;
    _selectedLedgerId = null;
    _bumpDataRevision();
    notifyListeners();
  }

  /// Marks current session as requiring re-authentication (e.g. after password change).
  void requireReauthentication({String message = '登录已失效，请重新登录。'}) {
    _authError = message;
    _lastSyncResult = SyncResult(
      succeeded: false,
      phase: SyncPhase.authRequired,
      errorMessage: message,
    );
    notifyListeners();
  }

  /// Read-only connection test for logged-in `27 服务器设置 · 底部弹窗` (`20:4612`).
  /// Verifies reachability, protocol compatibility, and matching `instance_id`.
  Future<ServerConnectionResult> testActiveServerConnection() async {
    final session = _activeSession;
    if (session == null) {
      return (ok: false, message: '未登录', issue: null);
    }
    _isTestingActiveServerConnection = true;
    _activeServerConnectionStatus = null;
    notifyListeners();
    ServerConnectionResult result;
    try {
      final meta = await apiClient.testConnection(
        session.serverUrl,
        expectedInstanceId: session.instanceId,
      );
      result = (
        ok: true,
        message: '连接正常（协议 v${meta.protocolVersion} · ${meta.health}）',
        issue: null,
      );
    } on CashewApiException catch (e) {
      result = (ok: false, message: e.message, issue: e.compatibilityIssue);
    } catch (e) {
      result = (ok: false, message: '连接测试失败：$e', issue: null);
    }
    _activeServerConnectionStatus = result;
    _isTestingActiveServerConnection = false;
    notifyListeners();
    return result;
  }

  Future<ChangePasswordResponse> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final session = _requireSession();
    return _runAuthenticatedCall(
      (token) => apiClient.changePassword(
        session.serverUrl,
        token,
        ChangePasswordRequest(
          currentPassword: currentPassword,
          newPassword: newPassword,
        ),
      ),
    );
  }

  Future<List<RegistrationInviteDto>> listRegistrationInvites() async {
    final session = _activeSession;
    if (session == null) return const [];
    return _runAuthenticatedCall(
      (token) => apiClient.listRegistrationInvites(session.serverUrl, token),
    );
  }

  Future<RegistrationInviteDto> createRegistrationInvite({String? note}) async {
    final session = _requireSession();
    return _runAuthenticatedCall(
      (token) => apiClient.createRegistrationInvite(
        session.serverUrl,
        token,
        request: CreateRegistrationInviteRequest(note: note),
      ),
    );
  }

  Future<RegistrationInviteDto> revokeRegistrationInvite(
    String inviteId,
  ) async {
    final session = _requireSession();
    return _runAuthenticatedCall(
      (token) => apiClient.revokeRegistrationInvite(
        session.serverUrl,
        token,
        inviteId,
      ),
    );
  }

  Future<void> resolveConflictKeepServer(String draftId) async {
    await conflictResolutionService.resolveKeepServer(draftId);
    await _reloadLocalLedgerState();
    notifyListeners();
  }

  Future<String> resolveConflictKeepLocal(
    String draftId, {
    Map<String, Object?>? editedPayload,
  }) async {
    final newMutId = await conflictResolutionService.resolveKeepLocal(
      draftId,
      editedPayload: editedPayload,
    );
    await _reloadLocalLedgerState();
    notifyListeners();
    return newMutId;
  }

  Future<({String newEntityId, String newMutationId})> resolveConflictSaveAsNew(
    String draftId, {
    Map<String, Object?>? editedPayload,
  }) async {
    final result = await conflictResolutionService.resolveSaveAsNewRecord(
      draftId,
      editedPayload: editedPayload,
    );
    await _reloadLocalLedgerState();
    notifyListeners();
    return result;
  }

  Future<void> resolveConflictDiscard(String draftId) async {
    await conflictResolutionService.resolveDiscard(draftId);
    await _reloadLocalLedgerState();
    notifyListeners();
  }

  Future<void> discardNetworkFailure(String mutationId) async {
    await conflictResolutionService.discardNetworkFailure(mutationId);
    await _reloadLocalLedgerState();
    notifyListeners();
  }

  Future<void> reloadPendingConflicts() async {
    final session = _activeSession;
    if (session == null) {
      _openConflictDrafts = const [];
      _networkFailedOutbox = const [];
      return;
    }
    _openConflictDrafts = await conflictResolutionService.listOpenDrafts(
      session.instanceId,
      session.userId,
    );
    _networkFailedOutbox = await conflictResolutionService.listNetworkFailures(
      session.instanceId,
      session.userId,
    );
  }

  Future<void> _reloadLocalAccounts() async {
    final session = _activeSession;
    if (session == null) {
      _accounts = const [];
      _boundAccountsByLedger = const {};
      _pendingOutboxCount = 0;
      return;
    }
    _accounts = await accountRepository.listAccounts(
      session.instanceId,
      session.userId,
    );
    final boundRows =
        await (database.select(database.localLedgerBoundAccounts)..where(
              (t) =>
                  t.instanceId.equals(session.instanceId) &
                  t.userId.equals(session.userId),
            ))
            .get();
    final grouped = <String, List<LocalLedgerBoundAccount>>{};
    for (final row in boundRows) {
      grouped
          .putIfAbsent(row.ledgerId, () => <LocalLedgerBoundAccount>[])
          .add(row);
    }
    _boundAccountsByLedger = grouped;
    _pendingOutboxCount =
        (await transactionRepository.outbox.listActiveMutations(
          session.instanceId,
          session.userId,
        )).length;
    _bumpDataRevision();
  }

  Future<void> _reloadLocalTransactions() async {
    final session = _activeSession;
    if (session == null) {
      _allTransactions = const [];
      _ledgerTransactions = const [];
      _bumpDataRevision();
      return;
    }
    _allTransactions = await transactionRepository.listAllActiveTransactions(
      session.instanceId,
      session.userId,
    );
    // The active snapshot already has the ledger query's filters and order.
    final ledgerId = _selectedLedgerId;
    _ledgerTransactions = ledgerId == null
        ? const []
        : _allTransactions
              .where((tx) => tx.ledgerId == ledgerId)
              .toList(growable: false);
    _bumpDataRevision();
  }

  Future<void> _reloadLocalLedgerState() async {
    final session = _activeSession;
    if (session == null) {
      _ledgers = const [];
      _categories = const [];
      _allCategories = const [];
      _accounts = const [];
      _boundAccountsByLedger = const {};
      _allTransactions = const [];
      _ledgerTransactions = const [];
      _savingPlans = const [];
      _accountAdjustments = const [];
      _accountValuations = const [];
      _recurringTasks = const [];
      _syncCursors = const [];
      _openConflictDrafts = const [];
      _networkFailedOutbox = const [];
      _pendingOutboxCount = 0;
      _selectedLedgerId = null;
      _bumpDataRevision();
      return;
    }
    _ledgers = await sessionRepository.listLedgersForSession(
      session.instanceId,
      session.userId,
    );
    final savedSelected = await preferencesRepository.getSelectedLedgerId();
    final visible = _ledgers.where((l) => l.hiddenAt == null).toList();
    if (savedSelected != null && visible.any((l) => l.id == savedSelected)) {
      _selectedLedgerId = savedSelected;
    } else if (visible.isNotEmpty) {
      _selectedLedgerId = visible.first.id;
    } else {
      _selectedLedgerId = null;
    }

    _allCategories =
        await (database.select(database.localCategories)
              ..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sort)]))
            .get();

    if (_selectedLedgerId != null) {
      _categories = await sessionRepository.listCategoriesForLedger(
        session.instanceId,
        session.userId,
        _selectedLedgerId!,
      );
    } else {
      _categories = const [];
    }
    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    await _reloadSavingPlansAndExtras();
    await reloadPendingConflicts();
    _pendingOutboxCount =
        (await transactionRepository.outbox.listActiveMutations(
          session.instanceId,
          session.userId,
        )).length;
  }

  Future<void> _reloadSavingPlansAndExtras() async {
    final session = _activeSession;
    if (session == null) {
      _savingPlans = const [];
      _accountAdjustments = const [];
      _accountValuations = const [];
      _recurringTasks = const [];
      _syncCursors = const [];
      return;
    }
    _savingPlans =
        await (database.select(database.localSavingPlans)
              ..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    _accountAdjustments =
        await (database.select(database.localAccountAdjustments)
              ..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.effectiveDate)]))
            .get();
    _accountValuations =
        await (database.select(database.localAccountValuations)
              ..where(
                (t) =>
                    t.instanceId.equals(session.instanceId) &
                    t.userId.equals(session.userId) &
                    t.deletedAt.isNull(),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.effectiveDate)]))
            .get();
    final taskRows =
        await (database.select(database.localRecurringTasks)..where(
              (t) =>
                  t.instanceId.equals(session.instanceId) &
                  t.userId.equals(session.userId),
            ))
            .get();
    _recurringTasks = [
      for (final row in taskRows)
        RecurringTaskDto.fromJson(
          Map<String, dynamic>.from(
            jsonDecode(row.recordJson) as Map<dynamic, dynamic>,
          ),
        ),
    ].where((t) => t.deletedAt == null).toList(growable: false);
    _syncCursors =
        await (database.select(database.syncCursors)..where(
              (t) =>
                  t.instanceId.equals(session.instanceId) &
                  t.userId.equals(session.userId),
            ))
            .get();
    _bumpDataRevision();
  }

  // ---- Saving Plans (Personal Domain, §10) ----

  Future<void> _requirePlanAccount(ServerSession session, String? id) async {
    final account = id == null || id.isEmpty
        ? null
        : await (database.select(database.localAccounts)..where(
                (a) =>
                    a.instanceId.equals(session.instanceId) &
                    a.userId.equals(session.userId) &
                    a.id.equals(id) &
                    a.archivedAt.isNull() &
                    a.deletedAt.isNull(),
              ))
              .getSingleOrNull();
    if (account == null) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请选择本人未归档的绑定账户',
      );
    }
    if (account.accountGroup == AccountCatalog.groupInvestment) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '投资理财账户不可绑定存钱计划',
      );
    }
  }

  Future<LocalSavingPlan> createSavingPlan({
    required String name,
    required String icon,
    required int targetAmountCent,
    required String accountId,
    required String startDate,
    String? endDate,
  }) async {
    final session = _requireSession();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请输入存钱计划名称',
      );
    }
    if (targetAmountCent <= 0) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '目标金额必须大于 0',
      );
    }
    if (endDate != null &&
        endDate.isNotEmpty &&
        endDate.compareTo(startDate) < 0) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '截止日期不能早于开始日期',
      );
    }
    if (_savingPlans.any((p) => p.name == trimmed && p.deletedAt == null)) {
      throw AccountStorageException(
        errorCode: 'SAVING_PLAN_NAME_CONFLICT',
        message: '已存在同名存钱计划「$trimmed」',
      );
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final id = _uuid.v4();
    final normEnd = (endDate != null && endDate.isNotEmpty) ? endDate : null;
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      await _requirePlanAccount(session, accountId);
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [accountId],
      );
      await database
          .into(database.localSavingPlans)
          .insert(
            LocalSavingPlansCompanion.insert(
              id: id,
              instanceId: session.instanceId,
              userId: session.userId,
              name: trimmed,
              icon: Value(icon),
              targetAmountCent: targetAmountCent,
              accountId: Value(accountId),
              startDate: startDate,
              endDate: Value(normEnd),
              status: const Value('active'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'saving_plan',
        operation: 'create',
        entityId: id,
        dependsOn: deps,
        payload: {
          'name': trimmed,
          'icon': icon,
          'target_amount_cent': targetAmountCent,
          'account_id': accountId,
          'start_date': startDate,
          'end_date': normEnd,
        },
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
    return _savingPlans.firstWhere((p) => p.id == id);
  }

  Future<void> updateSavingPlan({
    required String planId,
    required String name,
    required String icon,
    required int targetAmountCent,
    required String accountId,
    required String startDate,
    String? endDate,
  }) async {
    final session = _requireSession();
    final existing = _savingPlans.firstWhere((p) => p.id == planId);
    final trimmed = name.trim();
    if (trimmed.isEmpty || targetAmountCent <= 0) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请填写有效的计划名称和目标金额',
      );
    }
    if (endDate != null &&
        endDate.isNotEmpty &&
        endDate.compareTo(startDate) < 0) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '截止日期不能早于开始日期',
      );
    }
    if (_savingPlans.any(
      (p) => p.id != planId && p.name == trimmed && p.deletedAt == null,
    )) {
      throw AccountStorageException(
        errorCode: 'SAVING_PLAN_NAME_CONFLICT',
        message: '已存在同名存钱计划「$trimmed」',
      );
    }
    final linked = _allTransactions.where(
      (t) => t.deletedAt == null && t.savingPlanId == planId,
    );
    for (final tx in linked) {
      if (tx.bizDate.compareTo(startDate) < 0 ||
          (endDate != null &&
              endDate.isNotEmpty &&
              tx.bizDate.compareTo(endDate) > 0)) {
        throw const AccountStorageException(
          errorCode: 'SAVING_PLAN_EXISTING_LINK_MISMATCH',
          message: '已有存入记录落在修改后的日期范围外，请先调整关联记录',
        );
      }
      final destAcc = tx.type == 'transfer' ? tx.toAccountId : tx.accountId;
      if (destAcc != accountId) {
        throw const AccountStorageException(
          errorCode: 'SAVING_PLAN_EXISTING_LINK_MISMATCH',
          message: '已有存入记录到账账户与新绑定账户不一致，请先处理关联记录',
        );
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final normEnd = (endDate != null && endDate.isNotEmpty) ? endDate : null;
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      await _requirePlanAccount(session, accountId);
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [planId, accountId],
      );
      await (database.update(database.localSavingPlans)..where(
            (t) =>
                t.instanceId.equals(session.instanceId) &
                t.userId.equals(session.userId) &
                t.id.equals(planId),
          ))
          .write(
            LocalSavingPlansCompanion(
              name: Value(trimmed),
              icon: Value(icon),
              targetAmountCent: Value(targetAmountCent),
              accountId: Value(accountId),
              startDate: Value(startDate),
              endDate: Value(normEnd),
              updatedAt: Value(now),
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'saving_plan',
        operation: 'update',
        entityId: planId,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: {
          'name': trimmed,
          'icon': icon,
          'target_amount_cent': targetAmountCent,
          'account_id': accountId,
          'start_date': startDate,
          'end_date': normEnd,
          'status': existing.status,
        },
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  Future<void> setSavingPlanArchived(String planId, bool archived) async {
    final session = _requireSession();
    final existing = _savingPlans.firstWhere((p) => p.id == planId);
    final now = DateTime.now().toUtc().toIso8601String();
    final nextStatus = archived ? 'archived' : 'active';
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      if (!archived) await _requirePlanAccount(session, existing.accountId);
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [planId],
      );
      await (database.update(database.localSavingPlans)..where(
            (t) =>
                t.instanceId.equals(session.instanceId) &
                t.userId.equals(session.userId) &
                t.id.equals(planId),
          ))
          .write(
            LocalSavingPlansCompanion(
              status: Value(nextStatus),
              updatedAt: Value(now),
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'saving_plan',
        operation: 'update',
        entityId: planId,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: {
          'name': existing.name,
          'icon': existing.icon,
          'target_amount_cent': existing.targetAmountCent,
          'account_id': existing.accountId,
          'start_date': existing.startDate,
          'end_date': existing.endDate,
          'status': nextStatus,
        },
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  Future<void> deleteSavingPlan(String planId) async {
    final session = _requireSession();
    final existing = _savingPlans.firstWhere((p) => p.id == planId);
    final hasDeposits = _allTransactions.any(
      (t) => t.deletedAt == null && t.savingPlanId == planId,
    );
    if (hasDeposits) {
      throw const AccountStorageException(
        errorCode: 'ENTITY_REFERENCED_ARCHIVE_ONLY',
        message: '该存钱计划已有存入记录，仅支持归档',
      );
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [planId],
      );
      await (database.update(database.localSavingPlans)..where(
            (t) =>
                t.instanceId.equals(session.instanceId) &
                t.userId.equals(session.userId) &
                t.id.equals(planId),
          ))
          .write(
            LocalSavingPlansCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'saving_plan',
        operation: 'delete',
        entityId: planId,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: const {},
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  /// Atomically archives an account and optionally archives all active saving plans bound to it (§10.3).
  /// Executed as a SINGLE local Drift transaction & SINGLE `account:archive` Outbox mutation so the
  /// server archives the account and its bound saving plans atomically in one transaction.
  Future<void> archiveAccountWithBoundPlans({
    required String accountId,
    required bool archiveBoundPlans,
  }) async {
    final session = _requireSession();
    await accountRepository.archiveAccountOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      mutationId: _uuid.v4(),
      archiveBoundSavingPlans: archiveBoundPlans,
    );
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  /// Atomically shifts `opening_effective_date` (and optionally `opening_balance_cent`) for one
  /// or two affected accounts AND creates/updates the triggering transaction in a SINGLE Drift
  /// SQLite transaction (§5.3). If transaction save fails, all account shifts roll back cleanly.
  Future<void> shiftOpeningDatesAndSaveTransaction({
    required List<AccountOpeningShiftMutation> accountShifts,
    String? editingTransactionId,
    required String type,
    required int amountCent,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    String? originalTransactionId,
    String? ledgerId,
    bool clearLedgerId = false,
    String? savingPlanId,
    bool clearSavingPlanId = false,
    required String bizDate,
    String? bizTime,
    String? note,
  }) async {
    final session = _requireSession();
    final today = todayBizDate;
    await database.transaction(() async {
      for (final shift in accountShifts) {
        final acc = shift.account;
        await accountRepository.updateAccountOffline(
          instanceId: session.instanceId,
          userId: session.userId,
          accountId: acc.id,
          mutationId: _uuid.v4(),
          name: acc.name,
          iconKey: acc.iconKey,
          note: acc.note,
          includeInNetWorth: acc.includeInNetWorth,
          openingBalanceCent: shift.newOpeningBalanceCent,
          openingEffectiveDate: shift.newOpeningBalanceCent == 0
              ? null
              : shift.newOpeningEffectiveDate,
          sort: acc.sort,
          creditLimitCent: acc.creditLimitCent,
          statementDay: acc.statementDay,
          dueDayRule:
              (acc.dueDayRuleType != null && acc.dueDayRuleValue != null)
              ? CreditCardDueDayRule(
                  ruleType: acc.dueDayRuleType!,
                  value: acc.dueDayRuleValue!,
                )
              : null,
          statementDayInclusion: acc.statementDayInclusion,
          clientBizDateFallback: today,
        );
      }

      if (editingTransactionId != null) {
        await transactionRepository.updateTransactionOffline(
          instanceId: session.instanceId,
          userId: session.userId,
          transactionId: editingTransactionId,
          mutationId: _uuid.v4(),
          amountCent: amountCent,
          accountId: accountId,
          toAccountId: toAccountId,
          categoryId: categoryId,
          originalTransactionId: originalTransactionId,
          ledgerId: ledgerId,
          clearLedgerId: clearLedgerId,
          savingPlanId: savingPlanId,
          clearSavingPlanId: clearSavingPlanId,
          bizDate: bizDate,
          bizTime: bizTime,
          note: note,
        );
      } else if (type == 'transfer') {
        final targetToId = toAccountId!;
        if (!isOwnAccount(targetToId)) {
          final targetLedgerId = ledgerId ?? selectedLedger?.id;
          if (targetLedgerId == null) {
            throw const TransactionStorageException(
              errorCode: 'LEDGER_NOT_FOUND',
              message: '跨成员转账必须指定归属账本',
            );
          }
          await transactionRepository.createLedgerTransferOffline(
            instanceId: session.instanceId,
            userId: session.userId,
            ledgerId: targetLedgerId,
            transactionId: _uuid.v4(),
            mutationId: _uuid.v4(),
            amountCent: amountCent,
            fromAccountId: accountId,
            toAccountId: targetToId,
            bizDate: bizDate,
            bizTime: bizTime,
            note: note,
          );
        } else {
          await transactionRepository.createPersonalTransferOffline(
            instanceId: session.instanceId,
            userId: session.userId,
            transactionId: _uuid.v4(),
            mutationId: _uuid.v4(),
            amountCent: amountCent,
            fromAccountId: accountId,
            toAccountId: targetToId,
            ledgerId: ledgerId,
            savingPlanId: savingPlanId,
            bizDate: bizDate,
            bizTime: bizTime,
            note: note,
          );
        }
      } else {
        final targetLedgerId = ledgerId ?? selectedLedger?.id;
        if (targetLedgerId == null) {
          throw const TransactionStorageException(
            errorCode: 'LEDGER_NOT_FOUND',
            message: '请先选择账本',
          );
        }
        await transactionRepository.createLedgerTransactionOffline(
          instanceId: session.instanceId,
          userId: session.userId,
          ledgerId: targetLedgerId,
          transactionId: _uuid.v4(),
          mutationId: _uuid.v4(),
          type: type,
          amountCent: amountCent,
          accountId: accountId,
          categoryId: categoryId!,
          savingPlanId: savingPlanId,
          bizDate: bizDate,
          bizTime: bizTime,
          note: note,
        );
      }
    });

    await _reloadLocalAccounts();
    await _reloadLocalTransactions();
    notifyListeners();
  }

  /// Persists reordered account `sort` indices via offline Outbox mutations (§3.2).
  Future<void> reorderAccountsOffline(List<String> orderedAccountIds) async {
    final accById = {for (final a in _accounts) a.id: a};
    for (var i = 0; i < orderedAccountIds.length; i++) {
      final acc = accById[orderedAccountIds[i]];
      if (acc == null || acc.sort == i) continue;
      await updateAccountOffline(
        accountId: acc.id,
        name: acc.name,
        iconKey: acc.iconKey,
        note: acc.note,
        includeInNetWorth: acc.includeInNetWorth,
        openingBalanceCent: acc.openingBalanceCent,
        openingEffectiveDate: acc.openingEffectiveDate,
        sort: i,
        creditLimitCent: acc.creditLimitCent,
        statementDay: acc.statementDay,
        dueDayRule: (acc.dueDayRuleType != null && acc.dueDayRuleValue != null)
            ? CreditCardDueDayRule(
                ruleType: acc.dueDayRuleType!,
                value: acc.dueDayRuleValue!,
              )
            : null,
        statementDayInclusion: acc.statementDayInclusion,
      );
    }
  }

  Future<T> _runAuthenticatedCall<T>(
    Future<T> Function(String accessToken) fn,
  ) async {
    final session = _requireSession();
    try {
      final result = await tokenCoordinator.runAuthenticated(
        session,
        (currentSession) => fn(currentSession.accessToken),
      );
      final latest = await sessionRepository.getActiveSession();
      if (latest != null &&
          latest.instanceId == session.instanceId &&
          latest.userId == session.userId &&
          (latest.accessToken != session.accessToken ||
              latest.refreshToken != session.refreshToken ||
              latest.authEpoch != session.authEpoch ||
              latest.syncEpoch != session.syncEpoch)) {
        _activeSession = latest;
      }
      return result;
    } on CashewApiException catch (e) {
      final code = e.errorResponse?.errorCode;
      if (e.statusCode == 401 ||
          code == CashewErrorCode.authEpochMismatch ||
          code == CashewErrorCode.authRefreshRevoked) {
        requireReauthentication(message: e.message);
      }
      rethrow;
    }
  }

  // ---- Credit Card Split & Target-Balance Reconciliation (§8.1 / §8.2) ----

  Future<void> confirmCreditCardOpeningSplit({
    required String accountId,
    required String baselineStatementDate,
    required int openingBilledDebtCent,
  }) async {
    final session = _requireSession();
    final acc = _accounts.firstWhere((a) => a.id == accountId);
    final maxDebt = acc.openingBalanceCent < 0 ? -acc.openingBalanceCent : 0;
    if (openingBilledDebtCent < 0 || openingBilledDebtCent > maxDebt) {
      throw const AccountStorageException(
        errorCode: 'CREDIT_SPLIT_OUT_OF_RANGE',
        message: '已出账欠款须在 ¥0.00 与开卡总欠款之间',
      );
    }
    // Before any bookkeeping record exists, confirming the billed debt is still an account
    // initialization edit and works offline through the shared account update pipeline.
    if (!hasActiveBookkeepingRecords(accountId)) {
      CreditCardDueDayRule? dueRule;
      if (acc.dueDayRuleType != null && acc.dueDayRuleValue != null) {
        dueRule = CreditCardDueDayRule(
          ruleType: acc.dueDayRuleType!,
          value: acc.dueDayRuleValue!,
        );
      }
      await updateAccountOffline(
        accountId: acc.id,
        name: acc.name,
        iconKey: acc.iconKey,
        note: acc.note,
        includeInNetWorth: acc.includeInNetWorth,
        openingBalanceCent: acc.openingBalanceCent,
        openingEffectiveDate: acc.openingEffectiveDate,
        sort: acc.sort,
        creditLimitCent: acc.creditLimitCent,
        statementDay: acc.statementDay,
        dueDayRule: dueRule,
        statementDayInclusion: acc.statementDayInclusion,
        openingBilledDebtCent: openingBilledDebtCent,
        updateOpeningSplit: true,
        initializationOnly: true,
      );
      return;
    }
    final commandId = _uuid.v4();
    final updatedDto = await _runAuthenticatedCall(
      (token) => apiClient.confirmCreditCardSplit(
        session.serverUrl,
        token,
        accountId: accountId,
        commandId: commandId,
        instanceId: session.instanceId,
        syncEpoch: session.syncEpoch,
        baseSeq: acc.lastSeq,
        baselineStatementDate: baselineStatementDate,
        openingBilledDebtCent: openingBilledDebtCent,
      ),
    );
    await (database.update(database.localAccounts)..where(
          (t) =>
              t.instanceId.equals(session.instanceId) &
              t.userId.equals(session.userId) &
              t.id.equals(accountId),
        ))
        .write(
          LocalAccountsCompanion(
            debtBaselineState: Value(updatedDto.debtBaselineState),
            baselineStatementDate: Value(updatedDto.baselineStatementDate),
            openingBilledDebtCent: Value(updatedDto.openingBilledDebtCent),
            updatedAt: Value(updatedDto.updatedAt),
            lastSeq: Value(updatedDto.lastSeq),
          ),
        );
    await _reloadLocalAccounts();
    notifyListeners();
  }

  Future<void> updateCreditCardCycleSettings({
    required String accountId,
    int? creditLimitCent,
    int? statementDay,
    CreditCardDueDayRule? dueDayRule,
    String? statementDayInclusion,
  }) async {
    final acc = _accounts.firstWhere((a) => a.id == accountId);
    await updateAccountOffline(
      accountId: acc.id,
      name: acc.name,
      iconKey: acc.iconKey,
      note: acc.note,
      includeInNetWorth: acc.includeInNetWorth,
      openingBalanceCent: acc.openingBalanceCent,
      openingEffectiveDate: acc.openingEffectiveDate,
      sort: acc.sort,
      creditLimitCent: creditLimitCent,
      statementDay: statementDay,
      dueDayRule: dueDayRule,
      statementDayInclusion: statementDayInclusion,
    );
  }

  bool _payloadReferencesAccount(String payloadJson, String accountId) {
    try {
      final decoded = jsonDecode(payloadJson);
      if (decoded is Map) {
        return decoded['account_id']?.toString() == accountId ||
            decoded['to_account_id']?.toString() == accountId;
      }
    } catch (_) {}
    return false;
  }

  Future<LocalAccountAdjustment> createAccountAdjustment({
    required String accountId,
    required int targetBalanceCent,
    required String effectiveDate,
    String? reason,
  }) async {
    final session = _requireSession();
    final acc = _accounts.firstWhere((a) => a.id == accountId);
    if (acc.archivedAt != null) {
      throw const AccountStorageException(
        errorCode: 'ACCOUNT_ARCHIVED',
        message: '已归档账户不可新增对账调整',
      );
    }
    if (acc.openingEffectiveDate != null &&
        effectiveDate.compareTo(acc.openingEffectiveDate!) < 0) {
      throw const AccountStorageException(
        errorCode: 'OPENING_EFFECTIVE_DATE_VIOLATION',
        message: '对账生效日不能早于账户期初生效日',
      );
    }
    // §8.2 Precondition 1: check BOTH payload, conflict server_record_json AND
    // all SQLite transaction rows (including soft-deleted rows) so pending deletes
    // and account-swap edits cannot slip past!
    final allSqliteTxRows =
        await (database.select(database.localTransactions)..where(
              (t) =>
                  t.instanceId.equals(session.instanceId) &
                  t.userId.equals(session.userId),
            ))
            .get();
    final txById = {for (final t in allSqliteTxRows) t.id: t};
    bool touchesAccount(
      String entityType,
      String entityId,
      String payloadJson, {
      String? serverRecordJson,
    }) {
      if (entityId == accountId) return true;
      if (_payloadReferencesAccount(payloadJson, accountId)) return true;
      if (serverRecordJson != null &&
          _payloadReferencesAccount(serverRecordJson, accountId)) {
        return true;
      }
      if (entityType == 'transaction') {
        final tx = txById[entityId];
        if (tx != null &&
            (tx.accountId == accountId || tx.toAccountId == accountId)) {
          return true;
        }
      }
      return false;
    }

    final hasConflict = _openConflictDrafts.any(
      (d) => touchesAccount(
        d.entityType,
        d.entityId,
        d.localPayloadJson,
        serverRecordJson: d.serverRecordJson,
      ),
    );
    if (hasConflict) {
      throw const AccountStorageException(
        errorCode: 'ACCOUNT_PENDING_CONFLICT',
        message: '该账户存在待处理同步冲突（含关联流水），请先解决后再对账',
      );
    }
    final activeOutbox = await OutboxDependencyEngine(database)
        .listActiveMutations(session.instanceId, session.userId);
    final hasPendingOutbox = activeOutbox.any(
      (m) => touchesAccount(m.entityType, m.entityId, m.payloadJson),
    );
    if (hasPendingOutbox) {
      throw const AccountStorageException(
        errorCode: 'ACCOUNT_PENDING_OUTBOX',
        message: '该账户仍有未同步的本地草稿，请先完成同步后再核对余额',
      );
    }

    // §8.2 Precondition 2: require fresh consistent sync round AND reject if balance version moved
    final beforeVer = acc.accountBalanceVersion;
    final preSync = await syncNow();
    if (!preSync.succeeded || preSync.syncRoundId == null) {
      throw AccountStorageException(
        errorCode: 'SYNC_REQUIRED',
        message: preSync.errorMessage ?? '对账需要在线完成最新同步，请检查网络连接',
      );
    }
    final freshAcc = _accounts.firstWhere((a) => a.id == accountId);
    if (freshAcc.accountBalanceVersion != beforeVer) {
      throw const AccountStorageException(
        errorCode: 'ACCOUNT_BALANCE_VERSION_MISMATCH',
        message: '同步后该账户余额已发生变化，请基于最新余额重新核对后再提交对账',
      );
    }
    final id = _uuid.v4();
    final commandId = _uuid.v4();
    final resp = await _runAuthenticatedCall(
      (token) => apiClient.createAccountAdjustment(
        session.serverUrl,
        token,
        accountId: accountId,
        id: id,
        commandId: commandId,
        instanceId: session.instanceId,
        syncEpoch: session.syncEpoch,
        syncRoundId: preSync.syncRoundId!,
        targetBalanceCent: targetBalanceCent.toString(),
        effectiveDate: effectiveDate,
        reason: reason?.trim().isEmpty == true ? null : reason?.trim(),
        baselineAccountVersion: freshAcc.accountBalanceVersion,
      ),
    );
    try {
      await syncNow();
    } catch (_) {
      // Server already committed adjustment; fall back to response DTO below.
    }
    final synced = _accountAdjustments.where((a) => a.id == id).firstOrNull;
    if (synced != null) return synced;
    final adjMap = resp['adjustment'];
    if (adjMap is Map) {
      final dto = AccountAdjustmentDto.fromJson(
        Map<String, dynamic>.from(adjMap),
      );
      await database
          .into(database.localAccountAdjustments)
          .insertOnConflictUpdate(
            LocalAccountAdjustmentsCompanion.insert(
              id: dto.id,
              instanceId: session.instanceId,
              userId: session.userId,
              accountId: dto.accountId,
              deltaCent: int.parse(dto.deltaCent),
              targetBalanceCent: int.parse(dto.targetBalanceCent),
              effectiveDate: dto.effectiveDate,
              reason: Value(dto.reason),
              baselineAccountVersion: Value(dto.baselineAccountVersion),
              createdAt: dto.createdAt,
              updatedAt: dto.updatedAt,
              deletedAt: Value(dto.deletedAt),
              lastSeq: Value(dto.lastSeq),
            ),
          );
      await _reloadSavingPlansAndExtras();
      notifyListeners();
      return _accountAdjustments.firstWhere((a) => a.id == dto.id);
    }
    throw const AccountStorageException(
      errorCode: 'SYNC_REQUIRED',
      message: '对账已提交，但本地同步刷新失败，请稍后手动同步',
    );
  }

  /// Creates an offline market-value re-estimation for an investment account
  /// (`docs/design.md` §5.8). Unlike reconciliation adjustments, valuations are
  /// plain personal-domain records so they work without a network round-trip.
  Future<LocalAccountValuation> createAccountValuation({
    required String accountId,
    required int targetBalanceCent,
    required String effectiveDate,
    String? reason,
  }) async {
    final session = _requireSession();
    final acc = _accounts.firstWhere((a) => a.id == accountId);
    if (acc.accountGroup != AccountCatalog.groupInvestment) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '仅投资理财账户支持市值重估',
      );
    }
    final currentBalance = AccountBalanceEngine.computeAccountBalanceAsOf(
      account: BalanceAccountInput(
        id: acc.id,
        accountGroup: acc.accountGroup,
        includeInNetWorth: acc.includeInNetWorth,
        openingBalanceCent: acc.openingBalanceCent,
        openingEffectiveDate: acc.openingEffectiveDate,
        archivedAt: acc.archivedAt,
        deletedAt: acc.deletedAt,
      ),
      transactions: _toBalanceInputs(_allTransactions),
      adjustments: _accountAdjustments
          .map(
            (adj) => BalanceAdjustmentInput(
              id: adj.id,
              accountId: adj.accountId,
              deltaCent: adj.deltaCent,
              effectiveDate: adj.effectiveDate,
              deletedAt: adj.deletedAt,
            ),
          )
          .toList(growable: false),
      valuations: _toValuationInputs(),
      asOfDate: effectiveDate,
    );
    final deltaCent = targetBalanceCent - currentBalance;
    final created = await accountRepository.createValuationOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      accountId: accountId,
      valuationId: _uuid.v4(),
      mutationId: _uuid.v4(),
      deltaCent: deltaCent,
      targetBalanceCent: targetBalanceCent,
      effectiveDate: effectiveDate,
      reason: reason,
    );
    await _reloadSavingPlansAndExtras();
    notifyListeners();
    return created;
  }

  Future<void> deleteAccountValuation(String valuationId) async {
    final session = _requireSession();
    await accountRepository.deleteValuationOffline(
      instanceId: session.instanceId,
      userId: session.userId,
      valuationId: valuationId,
      mutationId: _uuid.v4(),
    );
    await _reloadSavingPlansAndExtras();
    notifyListeners();
  }

  // ---- Recurring Tasks (Personal Domain, §9) ----

  Future<void> saveRecurringTask({
    String? existingId,
    required String name,
    required String type, // 'expense' | 'income' | 'transfer'
    required int amountCent,
    required String accountId,
    String? toAccountId,
    String? ledgerId,
    String? categoryId,
    String? note,
    required RecurringRule rule,
    required String startDate,
    String? endDate,
    bool enabled = true,
  }) async {
    final session = _requireSession();
    final trimmed = name.trim();
    if (trimmed.isEmpty || amountCent <= 0) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请填写有效的任务名称和金额',
      );
    }
    if (ledgerId == null || ledgerId.isEmpty) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请选择归属账本',
      );
    }
    final invalidDay = switch (rule.frequency) {
      'monthly' => (rule.dayOfMonth ?? 0) < 1 || (rule.dayOfMonth ?? 0) > 28,
      'yearly' =>
        (rule.dayOfYearMonth ?? 0) < 1 || (rule.dayOfYearMonth ?? 0) > 28,
      _ => false,
    };
    if (invalidDay) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '执行日期最多为 28 号',
      );
    }
    if (!RecurringRule.isValidExecutionTime(rule.executionTime)) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '执行时间格式须为 HH:mm',
      );
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = existingId == null
        ? null
        : _recurringTasks.cast<RecurringTaskDto?>().firstWhere(
            (t) => t?.id == existingId,
            orElse: () => null,
          );
    final id = existingId ?? _uuid.v4();
    final linkedLedger = _ledgers.cast<LocalLedger?>().firstWhere(
      (l) => l?.id == ledgerId,
      orElse: () => null,
    );
    final tpl = RecurringTxnTemplate(
      type: type,
      amountCent: amountCent,
      accountId: accountId,
      toAccountId: toAccountId,
      categoryId: categoryId,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );
    // Preserve server-authoritative execution position & lastSeq on edit (§9)!
    final dto = RecurringTaskDto(
      id: id,
      userId: session.userId,
      name: trimmed,
      ledgerId: ledgerId,
      detachedLedgerName: null,
      detachedCategoryName: null,
      txnTemplate: tpl,
      rule: rule,
      startDate: startDate,
      endDate: endDate?.isEmpty == true ? null : endDate,
      enabled: enabled,
      nextRunAt: existing != null
          ? existing.nextRunAt
          : (enabled ? startDate : null),
      lastGeneratedOccurrence: existing?.lastGeneratedOccurrence,
      pausedReason: existing != null
          ? (enabled ? null : existing.pausedReason)
          : (enabled ? null : 'manual_pause'),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      deletedAt: null,
      lastSeq: existing?.lastSeq ?? '0',
    );
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [
          if (existing != null) id,
          accountId,
          ?toAccountId,
          ?categoryId,
        ],
      );
      await database
          .into(database.localRecurringTasks)
          .insertOnConflictUpdate(
            LocalRecurringTasksCompanion.insert(
              instanceId: session.instanceId,
              userId: session.userId,
              id: id,
              ledgerId: Value(ledgerId),
              categoryId: Value(categoryId),
              accountId: accountId,
              toAccountId: Value(toAccountId),
              recordJson: jsonEncode(dto.toJson()),
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'recurring_task',
        operation: existing == null ? 'create' : 'update',
        entityId: id,
        ledgerId: linkedLedger?.id,
        membershipEpoch: linkedLedger?.membershipEpoch,
        contentEpoch: linkedLedger?.contentEpoch,
        baseSeq: existing?.lastSeq,
        dependsOn: deps,
        payload: {
          'name': trimmed,
          'ledger_id': ledgerId,
          'txn_template': tpl.toJson(),
          'rule': rule.toJson(),
          'start_date': startDate,
          'end_date': endDate?.isEmpty == true ? null : endDate,
          'enabled': enabled,
        },
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  Future<void> toggleRecurringTask(String taskId, bool enabled) async {
    final session = _requireSession();
    final existing = _recurringTasks.firstWhere((t) => t.id == taskId);
    if (enabled) {
      final template = existing.txnTemplate;
      final activeOwnIds = _accounts
          .where((a) => a.deletedAt == null && a.archivedAt == null)
          .map((a) => a.id)
          .toSet();
      final ledgerId = existing.ledgerId;
      final validLedger =
          ledgerId != null &&
          _ledgers.any((l) => l.id == ledgerId && l.deletedAt == null);
      final ledgerBound = ledgerId == null
          ? const <LocalLedgerBoundAccount>[]
          : boundAccountsForLedger(ledgerId);
      final ledgerHasBindings = ledgerBound.isNotEmpty;
      final activeBoundIds = ledgerBound
          .where((b) => b.archivedAt == null)
          .map((b) => b.accountId)
          .toSet();
      final activeMemberBoundIds = ledgerBound
          .where((b) => b.archivedAt == null && b.ownerUserId != session.userId)
          .map((b) => b.accountId)
          .toSet();

      bool isValidAccount(String? accId, {required bool allowMemberInflow}) {
        if (accId == null || accId.isEmpty) return false;
        if (activeOwnIds.contains(accId)) {
          return !ledgerHasBindings || activeBoundIds.contains(accId);
        }
        return allowMemberInflow && activeMemberBoundIds.contains(accId);
      }

      final validPrimary = isValidAccount(
        template.accountId,
        allowMemberInflow: template.type == 'income',
      );
      final validTarget = template.type == 'transfer'
          ? validLedger &&
                isValidAccount(template.toAccountId, allowMemberInflow: true) &&
                template.accountId != template.toAccountId
          : validLedger &&
                _allCategories.any(
                  (c) =>
                      c.id == template.categoryId &&
                      c.ledgerId == ledgerId &&
                      c.kind == template.type &&
                      c.archivedAt == null &&
                      c.deletedAt == null,
                );
      final invalidDay = switch (existing.rule.frequency) {
        'monthly' =>
          (existing.rule.dayOfMonth ?? 0) < 1 ||
              (existing.rule.dayOfMonth ?? 0) > 28,
        'yearly' =>
          (existing.rule.dayOfYearMonth ?? 0) < 1 ||
              (existing.rule.dayOfYearMonth ?? 0) > 28,
        _ => false,
      };
      if (!validPrimary || !validTarget || invalidDay) {
        throw const AccountStorageException(
          errorCode: 'VALIDATION_FAILED',
          message: '请先编辑任务，重新选择有效的已绑定账户、账本、分类及不超过 28 号的执行日期',
        );
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final linkedLedger = existing.ledgerId == null
        ? null
        : _ledgers.cast<LocalLedger?>().firstWhere(
            (l) => l?.id == existing.ledgerId,
            orElse: () => null,
          );
    final updated = RecurringTaskDto(
      id: existing.id,
      userId: existing.userId,
      name: existing.name,
      ledgerId: existing.ledgerId,
      detachedLedgerName: existing.detachedLedgerName,
      detachedCategoryName: existing.detachedCategoryName,
      txnTemplate: existing.txnTemplate,
      rule: existing.rule,
      startDate: existing.startDate,
      endDate: existing.endDate,
      enabled: enabled,
      nextRunAt: enabled ? existing.nextRunAt : null,
      lastGeneratedOccurrence: existing.lastGeneratedOccurrence,
      pausedReason: enabled ? null : 'manual_pause',
      createdAt: existing.createdAt,
      updatedAt: now,
      deletedAt: null,
      lastSeq: existing.lastSeq,
    );
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [taskId],
      );
      await database
          .into(database.localRecurringTasks)
          .insertOnConflictUpdate(
            LocalRecurringTasksCompanion.insert(
              instanceId: session.instanceId,
              userId: session.userId,
              id: taskId,
              ledgerId: Value(updated.ledgerId),
              categoryId: Value(updated.txnTemplate.categoryId),
              accountId: updated.txnTemplate.accountId,
              toAccountId: Value(updated.txnTemplate.toAccountId),
              recordJson: jsonEncode(updated.toJson()),
            ),
          );
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'recurring_task',
        operation: 'update',
        entityId: taskId,
        ledgerId: linkedLedger?.id,
        membershipEpoch: linkedLedger?.membershipEpoch,
        contentEpoch: linkedLedger?.contentEpoch,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: {'enabled': enabled},
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  Future<void> deleteRecurringTask(String taskId) async {
    final session = _requireSession();
    final existing = _recurringTasks.firstWhere((t) => t.id == taskId);
    final now = DateTime.now().toUtc().toIso8601String();
    final outbox = OutboxDependencyEngine(database);
    await database.transaction(() async {
      final deps = await outbox.findActiveMutationIdsForEntities(
        instanceId: session.instanceId,
        userId: session.userId,
        entityIds: [taskId],
      );
      await (database.delete(database.localRecurringTasks)..where(
            (t) =>
                t.instanceId.equals(session.instanceId) &
                t.userId.equals(session.userId) &
                t.id.equals(taskId),
          ))
          .go();
      await outbox.enqueueOrCoalesce(
        mutationId: _uuid.v4(),
        instanceId: session.instanceId,
        userId: session.userId,
        scope: 'user',
        entityType: 'recurring_task',
        operation: 'delete',
        entityId: taskId,
        baseSeq: existing.lastSeq,
        dependsOn: deps,
        payload: const {},
        timestamp: now,
      );
    });
    await _reloadSavingPlansAndExtras();
    await _reloadLocalAccounts();
    notifyListeners();
  }

  // ---- Destructive Ledger Commands: Online Preview + Frozen Version Commit + Retry Idempotency (§6.5 / §7.4) ----

  final Map<String, PendingLedgerCommand> _pendingLedgerCommands = {};

  PendingLedgerCommand? pendingClearCommand(String ledgerId) =>
      _pendingLedgerCommands['clear:$ledgerId'];

  PendingLedgerCommand? pendingMigrateCommand(
    String sourceLedgerId,
    String targetLedgerId,
  ) => _pendingLedgerCommands['migrate:$sourceLedgerId:$targetLedgerId'];

  void discardPendingClearCommand(String ledgerId) {
    _pendingLedgerCommands.remove('clear:$ledgerId');
  }

  void discardPendingMigrateCommand(
    String sourceLedgerId,
    String targetLedgerId,
  ) {
    _pendingLedgerCommands.remove('migrate:$sourceLedgerId:$targetLedgerId');
  }

  static bool _isDefinitiveClientRejection(Object error) {
    if (error is CashewApiException) {
      final code = error.statusCode;
      if (code != null && code >= 400 && code < 500) {
        return true;
      }
    }
    return false;
  }

  Future<Map<String, dynamic>> previewClearLedger(String ledgerId) async {
    final session = _requireSession();
    return _runAuthenticatedCall(
      (token) => apiClient.previewClearLedger(
        session.serverUrl,
        token,
        ledgerId: ledgerId,
      ),
    );
  }

  Future<LedgerCommandOutcome> clearLedgerTransactions(
    String ledgerId, {
    Map<String, dynamic>? previewSnapshot,
    String? commandId,
  }) async {
    final session = _requireSession();
    final key = 'clear:$ledgerId';
    final pending = _pendingLedgerCommands[key];
    final preview =
        previewSnapshot ??
        pending?.previewSnapshot ??
        await previewClearLedger(ledgerId);
    if (preview['can_execute'] != true) {
      throw const AccountStorageException(
        errorCode: 'SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS',
        message: '禁止直接清空包含其他成员有效流水的共享账本',
      );
    }
    final cmdId = commandId ?? pending?.commandId ?? _uuid.v4();
    _pendingLedgerCommands[key] = PendingLedgerCommand(
      commandId: cmdId,
      previewSnapshot: preview,
    );
    Map<String, dynamic> resp;
    try {
      resp = await _runAuthenticatedCall(
        (token) => apiClient.clearLedgerTransactions(
          session.serverUrl,
          token,
          ledgerId: ledgerId,
          commandId: cmdId,
          syncEpoch: session.syncEpoch,
          membershipEpoch: preview['membership_epoch'].toString(),
          expectedLedgerVersion: preview['expected_ledger_version'].toString(),
          contentEpoch: preview['content_epoch'].toString(),
        ),
      );
      _pendingLedgerCommands.remove(key);
    } catch (e) {
      if (_isDefinitiveClientRejection(e)) {
        _pendingLedgerCommands.remove(key);
      }
      rethrow;
    }
    final count = (resp['cleared_transaction_count'] as num?)?.toInt() ?? 0;
    try {
      final syncRes = await syncNow();
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: syncRes.succeeded,
        syncErrorMessage: syncRes.errorMessage,
      );
    } catch (e) {
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: false,
        syncErrorMessage: e.toString(),
      );
    }
  }

  Future<Map<String, dynamic>> previewMigrateLedger({
    required String sourceLedgerId,
    required String targetLedgerId,
  }) async {
    final session = _requireSession();
    if (sourceLedgerId == targetLedgerId) {
      throw const AccountStorageException(
        errorCode: 'LEDGER_MIGRATE_SAME_LEDGER',
        message: '源账本与目标账本不能相同',
      );
    }
    return _runAuthenticatedCall(
      (token) => apiClient.previewMigrateLedger(
        session.serverUrl,
        token,
        sourceLedgerId: sourceLedgerId,
        targetLedgerId: targetLedgerId,
      ),
    );
  }

  Future<LedgerCommandOutcome> migrateLedgerTransactions({
    required String sourceLedgerId,
    required String targetLedgerId,
    Map<String, dynamic>? previewSnapshot,
    String? commandId,
  }) async {
    final session = _requireSession();
    if (sourceLedgerId == targetLedgerId) {
      throw const AccountStorageException(
        errorCode: 'LEDGER_MIGRATE_SAME_LEDGER',
        message: '源账本与目标账本不能相同',
      );
    }
    final key = 'migrate:$sourceLedgerId:$targetLedgerId';
    final pending = _pendingLedgerCommands[key];
    final preview =
        previewSnapshot ??
        pending?.previewSnapshot ??
        await previewMigrateLedger(
          sourceLedgerId: sourceLedgerId,
          targetLedgerId: targetLedgerId,
        );
    if (preview['can_execute'] != true) {
      throw const AccountStorageException(
        errorCode: 'SHARED_LEDGER_CONTAINS_OTHER_MEMBERS_TXNS',
        message: '禁止迁移包含其他成员有效流水的共享账本',
      );
    }
    final cmdId = commandId ?? pending?.commandId ?? _uuid.v4();
    _pendingLedgerCommands[key] = PendingLedgerCommand(
      commandId: cmdId,
      previewSnapshot: preview,
    );
    Map<String, dynamic> resp;
    try {
      resp = await _runAuthenticatedCall(
        (token) => apiClient.migrateLedger(
          session.serverUrl,
          token,
          sourceLedgerId: sourceLedgerId,
          targetLedgerId: targetLedgerId,
          commandId: cmdId,
          syncEpoch: session.syncEpoch,
          sourceMembershipEpoch: preview['source_membership_epoch'].toString(),
          sourceExpectedLedgerVersion: preview['source_expected_ledger_version']
              .toString(),
          sourceContentEpoch: preview['source_content_epoch'].toString(),
          targetMembershipEpoch: preview['target_membership_epoch'].toString(),
          targetExpectedLedgerVersion: preview['target_expected_ledger_version']
              .toString(),
          targetContentEpoch: preview['target_content_epoch'].toString(),
        ),
      );
      _pendingLedgerCommands.remove(key);
    } catch (e) {
      if (_isDefinitiveClientRejection(e)) {
        _pendingLedgerCommands.remove(key);
      }
      rethrow;
    }
    final count = (resp['migrated_transaction_count'] as num?)?.toInt() ?? 0;
    try {
      final syncRes = await syncNow();
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: syncRes.succeeded,
        syncErrorMessage: syncRes.errorMessage,
      );
    } catch (e) {
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: false,
        syncErrorMessage: e.toString(),
      );
    }
  }

  // ---- CSV Export & Authoritative Online Precheck + Import (§13) ----

  /// Exports the ledger (or the personal transfers) as CSV.
  ///
  /// §13 requires the authoritative server export: it resolves a refund's
  /// `effective_key` even when the original row is soft-deleted, masks other
  /// members' private accounts and saving plans, and escapes formula-like text.
  /// The local snapshot is only a degraded offline fallback and is labelled as
  /// such so the user knows it cannot be re-imported unchanged.
  Future<CsvExportResult> exportCsvOnline({
    String? ledgerId,
    bool personalTransfersOnly = false,
  }) async {
    final session = _requireSession();
    if (!personalTransfersOnly &&
        (ledgerId == null || !_ledgers.any((l) => l.id == ledgerId))) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请先选择可用的账本',
      );
    }
    try {
      final csv = await _runAuthenticatedCall(
        (token) => apiClient.exportCsv(
          session.serverUrl,
          token,
          ledgerId: personalTransfersOnly ? null : ledgerId,
        ),
      );
      final end = csv.indexOf('\n');
      final header = csv.substring(
        csv.startsWith('\uFEFF') ? 1 : 0,
        end < 0 ? csv.length : end,
      );
      if (header.trimRight() != CsvCodecEngine.headers.join(',')) {
        throw const CashewApiException(
          kind: CashewApiErrorKind.invalidPayload,
          message: '导出文件表头无效',
        );
      }
      return CsvExportResult(csv: csv, isServerAuthoritative: true);
    } on CashewApiException catch (e) {
      if (e.kind != CashewApiErrorKind.networkUnreachable ||
          _activeSession != session) {
        rethrow;
      }
      return CsvExportResult(
        csv: exportLedgerCsv(
          ledgerId: ledgerId,
          personalTransfersOnly: personalTransfersOnly,
        ),
        isServerAuthoritative: false,
      );
    }
  }

  String exportLedgerCsv({
    String? ledgerId,
    bool personalTransfersOnly = false,
  }) {
    final session = _requireSession();
    final txns = personalTransfersOnly
        ? _allTransactions
              .where((t) => t.scope == 'user' && t.type == 'transfer')
              .toList()
        : _allTransactions
              .where(
                (t) =>
                    t.scope == 'ledger' &&
                    (ledgerId == null || t.ledgerId == ledgerId),
              )
              .toList();
    return CsvCodecEngine.exportTransactionsCsv(
      transactions: txns,
      accountById: {for (final a in _accounts) a.id: a},
      categoryById: {for (final c in _allCategories) c.id: c},
      ledgerById: {for (final l in _ledgers) l.id: l},
      savingPlanNameById: {for (final p in _savingPlans) p.id: p.name},
      currentUserId: session.userId,
    );
  }

  /// Calls authoritative server `/csv/precheck` endpoint (§13), returning
  /// server-verified insert/skip counts, opening_date_warnings, requires_unkeyed_confirmation,
  /// and line-level validation errors.
  Future<CsvServerPrecheckResult> precheckCsvOnline({
    required String csvText,
    String? targetLedgerId,
    bool personalTransfersOnly = false,
  }) async {
    final session = _requireSession();
    if (!personalTransfersOnly && targetLedgerId == null) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请先选择目标账本',
      );
    }
    final ledger = personalTransfersOnly
        ? null
        : _ledgers.firstWhere((l) => l.id == targetLedgerId);
    final resp = await _runAuthenticatedCall(
      (token) => apiClient.precheckCsv(
        session.serverUrl,
        token,
        csvText: csvText,
        ledgerId: personalTransfersOnly ? null : targetLedgerId,
      ),
    );
    if (!identical(session, _activeSession)) {
      throw const AccountStorageException(
        errorCode: 'AUTH_FORBIDDEN',
        message: '登录状态已变化，请重新预检',
      );
    }
    return CsvServerPrecheckResult._(
      CsvPrecheckResponse.fromJson(resp),
      (csvText, personalTransfersOnly, targetLedgerId),
      session,
      ledger,
    );
  }

  Future<LedgerCommandOutcome> commitCsvImport({
    required CsvServerPrecheckResult serverPrecheck,
    String? targetLedgerId,
    required String rawCsvText,
    bool personalTransfersOnly = false,
    bool confirmUnkeyedFingerprint = false,
    List<Map<String, Object?>>? openingDateAdjustments,
    String? commandId,
  }) async {
    final session = _requireSession();
    final ledger = serverPrecheck._ledger;
    if (!serverPrecheck.canImport ||
        !identical(session, serverPrecheck._session) ||
        serverPrecheck._input !=
            (rawCsvText, personalTransfersOnly, targetLedgerId) ||
        (ledger != null &&
            !_ledgers.any(
              (l) =>
                  l.id == ledger.id &&
                  l.membershipEpoch == ledger.membershipEpoch &&
                  l.contentEpoch == ledger.contentEpoch &&
                  l.ledgerVersion == ledger.ledgerVersion,
            )) ||
        (serverPrecheck.requiresUnkeyedConfirmation &&
            !confirmUnkeyedFingerprint)) {
      throw const AccountStorageException(
        errorCode: 'VALIDATION_FAILED',
        message: '请重新预检并确认当前 CSV 文件和导入目标',
      );
    }
    final adjJson =
        (openingDateAdjustments != null && openingDateAdjustments.isNotEmpty)
        ? jsonEncode(openingDateAdjustments)
        : null;
    final cmdId = serverPrecheck._attempts.putIfAbsent((
      confirmUnkeyedFingerprint,
      adjJson,
    ), () => commandId ?? _uuid.v4());
    final resp = await _runAuthenticatedCall(
      (token) => apiClient.importCsv(
        session.serverUrl,
        token,
        csvText: rawCsvText,
        commandId: cmdId,
        instanceId: session.instanceId,
        syncEpoch: session.syncEpoch,
        ledgerId: personalTransfersOnly ? null : targetLedgerId,
        membershipEpoch: ledger?.membershipEpoch,
        expectedLedgerVersion: ledger?.ledgerVersion,
        contentEpoch: ledger?.contentEpoch,
        confirmUnkeyedFingerprint: confirmUnkeyedFingerprint,
        previewId: serverPrecheck._response.previewId!,
        openingDateAdjustmentsJson: adjJson,
      ),
    );
    final count = (resp['inserted_count'] as num?)?.toInt() ?? 0;
    try {
      final syncRes = await syncNow();
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: syncRes.succeeded,
        syncErrorMessage: syncRes.errorMessage,
      );
    } catch (e) {
      return LedgerCommandOutcome(
        count: count,
        serverCommitted: true,
        localSynced: false,
        syncErrorMessage: e.toString(),
      );
    }
  }
}
