import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/domain/cashew_clock.dart';
import '../../core/domain/money_format.dart';
import '../../core/network/network.dart';
import '../../core/storage/storage.dart';
import '../../core/sync/sync.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import 'app_update_sheet.dart';

enum PendingSyncCategory {
  businessConflict('business_conflict', '业务冲突'),
  networkFailure('network_failure', '网络失败'),
  authOrEpoch('auth_or_epoch', '权限或代次变化');

  const PendingSyncCategory(this.wireKey, this.label);
  final String wireKey;
  final String label;
}

/// Pending Sync & Conflict Resolution screen (docs/design.md §6.4 & §6.7).
///
/// Displays 3 categorized buckets (网络失败 / 权限或代次变化 / 业务冲突) with
/// side-by-side local vs server comparison and spec-compliant resolution actions.
class PendingSyncScreen extends StatefulWidget {
  const PendingSyncScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<PendingSyncScreen> createState() => _PendingSyncScreenState();
}

enum _SyncOutcome { success, failure }

class _PendingSyncScreenState extends State<PendingSyncScreen>
    with SingleTickerProviderStateMixin {
  PendingSyncCategory _selectedCategory = PendingSyncCategory.businessConflict;
  String? _busyKey;
  String? _feedback;

  bool _syncBusy = false;
  _SyncOutcome? _syncOutcome;
  Timer? _syncOutcomeTimer;
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _syncOutcomeTimer?.cancel();
    _spin.dispose();
    super.dispose();
  }

  Future<void> _triggerSync() async {
    if (_syncBusy) return;
    _syncOutcomeTimer?.cancel();
    setState(() {
      _syncBusy = true;
      _syncOutcome = null;
    });
    _spin.repeat();
    SyncResult result;
    try {
      result = await widget.controller.syncNow();
    } catch (e) {
      result = SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: '$e',
      );
    }
    if (!mounted) return;
    _spin.stop();
    _spin.value = 0;
    final succeeded = result.succeeded;
    setState(() {
      _syncBusy = false;
      _syncOutcome = succeeded ? _SyncOutcome.success : _SyncOutcome.failure;
    });
    showCashewToast(
      context,
      succeeded ? '同步成功' : _syncFailureMessage(result),
      tone: succeeded ? CashewToastTone.success : CashewToastTone.error,
    );
    _syncOutcomeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _syncOutcome = null);
    });
  }

  String _syncFailureMessage(SyncResult result) {
    if (result.phase == SyncPhase.authRequired) return '同步失败：登录已失效，请重新登录';
    final detail = result.errorMessage?.trim();
    if (detail == null || detail.isEmpty) return '同步失败';
    return '同步失败：$detail';
  }

  Future<void> _runAction(String key, Future<void> Function() action) async {
    if (_busyKey != null) return;
    setState(() {
      _busyKey = key;
      _feedback = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _feedback = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  Future<void> _showEditAndRetryDialog(
    SyncConflictDraft draft, {
    required bool saveAsNew,
  }) async {
    if (_busyKey != null) return;
    final decoded = _tryDecodeMap(draft.localPayloadJson);
    final origId = decoded['type']?.toString() == 'refund'
        ? decoded['original_transaction_id']?.toString()
        : null;
    final origBizDate = origId == null
        ? null
        : widget.controller.allTransactions
              .where((t) => t.id == origId && t.deletedAt == null)
              .firstOrNull
              ?.bizDate;

    final edits = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _ConflictEditDialog(
        draft: draft,
        decoded: decoded,
        saveAsNew: saveAsNew,
        originalExpenseBizDate: origBizDate,
      ),
    );

    if (edits != null && mounted) {
      await _runAction(draft.draftId, () async {
        if (saveAsNew) {
          await widget.controller.resolveConflictSaveAsNew(
            draft.draftId,
            editedPayload: edits,
          );
        } else {
          await widget.controller.resolveConflictKeepLocal(
            draft.draftId,
            editedPayload: edits,
          );
        }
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
        child: SafeArea(
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final businessDrafts = ctrl.openConflictDrafts
                  .where((d) => d.category == 'business_conflict')
                  .toList(growable: false);
              final authEpochDrafts = ctrl.openConflictDrafts
                  .where((d) => d.category == 'auth_or_epoch')
                  .toList(growable: false);
              final networkItems = ctrl.networkFailedOutbox;
              final compatibility = ctrl.lastSyncResult?.compatibilityIssue;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: CashewBackTitleRow(
                      backKey: const Key('pending_sync_back_btn'),
                      title: '同步待处理',
                      titleStyle: CashewTypography.pageTitle(color: colors.ink),
                      onBack: () => Navigator.of(context).maybePop(),
                      trailing: _SyncActionButton(
                        key: const Key('pending_sync_retry_all_btn'),
                        busy: _syncBusy || ctrl.isSyncing,
                        outcome: _syncOutcome,
                        spin: _spin,
                        onTap: (_syncBusy || ctrl.isSyncing)
                            ? null
                            : _triggerSync,
                      ),
                    ),
                  ),

                  // 3-category filter capsules
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: CashewSpacing.s4,
                    ),
                    child: Row(
                      children: [
                        _CategoryPill(
                          key: const Key('pending_tab_business_conflict'),
                          label: PendingSyncCategory.businessConflict.label,
                          count: businessDrafts.length,
                          selected:
                              _selectedCategory ==
                              PendingSyncCategory.businessConflict,
                          onTap: () => setState(
                            () => _selectedCategory =
                                PendingSyncCategory.businessConflict,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _CategoryPill(
                          key: const Key('pending_tab_network_failure'),
                          label: PendingSyncCategory.networkFailure.label,
                          count: networkItems.length,
                          selected:
                              _selectedCategory ==
                              PendingSyncCategory.networkFailure,
                          onTap: () => setState(
                            () => _selectedCategory =
                                PendingSyncCategory.networkFailure,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _CategoryPill(
                          key: const Key('pending_tab_auth_or_epoch'),
                          label: PendingSyncCategory.authOrEpoch.label,
                          count: authEpochDrafts.length,
                          selected:
                              _selectedCategory ==
                              PendingSyncCategory.authOrEpoch,
                          onTap: () => setState(
                            () => _selectedCategory =
                                PendingSyncCategory.authOrEpoch,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_feedback != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.expenseSoftBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _feedback!,
                          style: CashewTypography.captionMedium(
                            color: colors.expense,
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 12),

                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        if (compatibility != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ctrl.lastSyncResult!.errorMessage!,
                                  style: CashewTypography.cjk(
                                    fontSize: 13,
                                    color: colors.pending,
                                  ),
                                ),
                                if (compatibility ==
                                    ServerCompatibilityIssue.appUpgrade)
                                  TextButton(
                                    onPressed: () => AppUpdateSheet.show(
                                      context,
                                      ctrl,
                                      checkImmediately: true,
                                    ),
                                    child: const Text('检查更新'),
                                  ),
                              ],
                            ),
                          ),
                        if (_selectedCategory ==
                            PendingSyncCategory.networkFailure)
                          ..._buildNetworkFailureList(networkItems)
                        else if (_selectedCategory ==
                            PendingSyncCategory.authOrEpoch)
                          ..._buildDraftList(authEpochDrafts)
                        else
                          ..._buildDraftList(businessDrafts),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _buildNetworkFailureList(List<OutboxMutation> items) {
    final colors = context.cashewColors;
    if (items.isEmpty) {
      return const [_EmptyCategoryCard(label: '当前无网络失败的待发记录')];
    }
    return [
      for (final item in items) ...[
        CashewGlassCard(
          key: Key('network_fail_card_${item.mutationId}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_entityLabel(item.entityType)} · ${_opLabel(item.operation)}',
                      style: CashewTypography.billTitle(color: colors.ink),
                    ),
                  ),
                  _CodeBadge(
                    code: item.lastErrorCode ?? 'NETWORK_ERROR',
                    color: colors.pending,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '已重试 ${item.retryCount} 次 · 保留原幂等键，联网后可安全重发',
                style: CashewTypography.caption(color: colors.ink3),
              ),
              const SizedBox(height: 8),
              _PayloadSummaryBox(
                title: '本地草稿',
                map: _tryDecodeMap(item.payloadJson),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: Key('network_discard_${item.mutationId}'),
                      onPressed: _busyKey != null
                          ? null
                          : () => _runAction(
                              item.mutationId,
                              () => widget.controller.discardNetworkFailure(
                                item.mutationId,
                              ),
                            ),
                      child: const Text('放弃'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CashewPrimaryButton(
                      key: Key('network_retry_${item.mutationId}'),
                      label: '手动重试',
                      isLoading: _busyKey == item.mutationId,
                      onPressed: () => _runAction(
                        item.mutationId,
                        widget.controller.syncNow,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: CashewSpacing.cardGap),
      ],
    ];
  }

  List<Widget> _buildDraftList(List<SyncConflictDraft> drafts) {
    if (drafts.isEmpty) {
      return [
        _EmptyCategoryCard(
          label: _selectedCategory == PendingSyncCategory.authOrEpoch
              ? '当前无权限或代次变化隔离草稿'
              : '当前无业务冲突草稿',
        ),
      ];
    }
    return [
      for (final draft in drafts) ...[
        _ConflictDraftCard(
          draft: draft,
          busy: _busyKey == draft.draftId,
          anyBusy: _busyKey != null,
          onKeepServer: () => _runAction(
            draft.draftId,
            () => widget.controller.resolveConflictKeepServer(draft.draftId),
          ),
          onKeepLocal: () => _runAction(
            draft.draftId,
            () => widget.controller.resolveConflictKeepLocal(draft.draftId),
          ),
          onSaveAsNew: () => _runAction(
            draft.draftId,
            () => widget.controller.resolveConflictSaveAsNew(draft.draftId),
          ),
          onEditAndRetry: () => _showEditAndRetryDialog(
            draft,
            saveAsNew: draft.operation == 'create',
          ),
          onDiscard: () => _runAction(
            draft.draftId,
            () => widget.controller.resolveConflictDiscard(draft.draftId),
          ),
        ),
        const SizedBox(height: CashewSpacing.cardGap),
      ],
    ];
  }
}

class _ConflictDraftCard extends StatelessWidget {
  const _ConflictDraftCard({
    required this.draft,
    required this.busy,
    this.anyBusy = false,
    required this.onKeepServer,
    required this.onKeepLocal,
    required this.onSaveAsNew,
    required this.onEditAndRetry,
    required this.onDiscard,
  });

  final SyncConflictDraft draft;
  final bool busy;
  final bool anyBusy;
  final VoidCallback onKeepServer;
  final VoidCallback onKeepLocal;
  final VoidCallback onSaveAsNew;
  final VoidCallback onEditAndRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final localMap = _tryDecodeMap(draft.localPayloadJson);
    final serverMap = draft.serverRecordJson == null
        ? null
        : _tryDecodeMap(draft.serverRecordJson!);
    final isTombstone =
        draft.serverDeleted || draft.errorCode == 'TOMBSTONE_CONFLICT';
    final isStaleReconcile =
        draft.errorCode == 'ACCOUNT_BALANCE_VERSION_MISMATCH';
    final isBaseSeq = draft.errorCode == 'BASE_SEQ_CONFLICT';
    final isAuthOrEpoch = draft.category == 'auth_or_epoch';

    return CashewGlassCard(
      key: Key('conflict_card_${draft.draftId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_entityLabel(draft.entityType)} · ${_opLabel(draft.operation)}',
                  style: CashewTypography.billTitle(color: colors.ink),
                ),
              ),
              _CodeBadge(
                code: draft.errorCode,
                color: isTombstone || isStaleReconcile
                    ? colors.expense
                    : colors.pending,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            draft.errorMessage,
            style: CashewTypography.caption(color: colors.ink2),
          ),
          const SizedBox(height: 10),

          // Side-by-side comparison: Local Draft vs Server Version
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _PayloadSummaryBox(title: '本地草稿', map: localMap),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: isTombstone
                    ? Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.expenseSoftBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '服务端版本',
                              style: CashewTypography.captionMedium(
                                color: colors.expense,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '记录已被删除（墓碑不可复活）',
                              style: CashewTypography.caption(
                                color: colors.expense,
                              ),
                            ),
                          ],
                        ),
                      )
                    : _PayloadSummaryBox(
                        title: '服务端版本',
                        map: serverMap,
                        emptyText: '服务端无对应记录',
                      ),
              ),
            ],
          ),

          if (isStaleReconcile) ...[
            const SizedBox(height: 10),
            Text(
              '对账基线已过期，严禁强行覆盖；请同步完成后基于最新余额重新核对。',
              style: CashewTypography.captionMedium(color: colors.expense),
            ),
          ],

          const SizedBox(height: 12),

          // Exact spec-compliant action buttons
          if (isStaleReconcile)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: Key('conflict_discard_${draft.draftId}'),
                onPressed: anyBusy ? null : onDiscard,
                child: const Text('放弃对账草稿'),
              ),
            )
          else if (isTombstone)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('conflict_discard_${draft.draftId}'),
                    onPressed: anyBusy ? null : onDiscard,
                    child: const Text('放弃修改'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_save_new_${draft.draftId}'),
                    label: '另存为新记录',
                    isLoading: busy,
                    onPressed: anyBusy ? null : onSaveAsNew,
                  ),
                ),
              ],
            )
          else if (isAuthOrEpoch)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('conflict_discard_${draft.draftId}'),
                    onPressed: anyBusy ? null : onDiscard,
                    child: const Text('放弃草稿'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_save_new_${draft.draftId}'),
                    label: '另存为新记录',
                    isLoading: busy,
                    onPressed: anyBusy ? null : onSaveAsNew,
                  ),
                ),
              ],
            )
          else if (isBaseSeq)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('conflict_keep_server_${draft.draftId}'),
                    onPressed: anyBusy ? null : onKeepServer,
                    child: const Text('保留服务端'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_keep_local_${draft.draftId}'),
                    label: '保留本地',
                    isLoading: busy,
                    onPressed: anyBusy ? null : onKeepLocal,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('conflict_discard_${draft.draftId}'),
                    onPressed: anyBusy ? null : onDiscard,
                    child: const Text('放弃'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_edit_retry_${draft.draftId}'),
                    label: '编辑重发',
                    isLoading: busy,
                    onPressed: anyBusy ? null : onEditAndRetry,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ConflictEditDialog extends StatefulWidget {
  const _ConflictEditDialog({
    required this.draft,
    required this.decoded,
    required this.saveAsNew,
    this.originalExpenseBizDate,
  });

  final SyncConflictDraft draft;
  final Map<String, Object?> decoded;
  final bool saveAsNew;
  final String? originalExpenseBizDate;

  @override
  State<_ConflictEditDialog> createState() => _ConflictEditDialogState();
}

class _ConflictEditDialogState extends State<_ConflictEditDialog> {
  late final TextEditingController _noteCtrl;
  int? _amountCent;
  late final TextEditingController _bizDateCtrl;
  String? _dialogError;

  bool get _isAccount => widget.draft.entityType == 'account';
  bool get _isTransaction => widget.draft.entityType == 'transaction';

  @override
  void initState() {
    super.initState();
    final d = widget.decoded;
    _noteCtrl = TextEditingController(
      text: (d['note'] ?? d['name'] ?? '').toString(),
    );
    _amountCent = d['amount_cent'] is int
        ? d['amount_cent'] as int
        : int.tryParse('${d['amount_cent'] ?? ''}');
    _bizDateCtrl = TextEditingController(
      text: (d['biz_date'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _bizDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAmount() async {
    final picked = await CashewAmountKeypadSheet.show(
      context,
      title: '金额（元）',
      initialCent: _amountCent,
      allowClear: true,
      clearLabel: '清除',
      sheetKey: const Key('conflict_edit_amount_keypad_sheet'),
      confirmKey: const Key('conflict_edit_amount_keypad_confirm_btn'),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _amountCent = picked.cents;
      _dialogError = null;
    });
  }

  void _confirm() {
    if (_isTransaction) {
      final amountCent = _amountCent;
      if (amountCent != null &&
          (amountCent <= 0 ||
              amountCent > CashewMoneyFormat.maxSingleAmountCent)) {
        setState(() => _dialogError = '金额须在 ¥0.01 至 ¥999,999,999.99 之间');
        return;
      }
      final d = _bizDateCtrl.text.trim();
      if (d.isNotEmpty && !CashewClock.isValidRealIsoDate(d)) {
        setState(() => _dialogError = '日期无效（须为真实公历日期 YYYY-MM-DD）');
        return;
      }
      // Refund date must be >= original expense date (over-refund amount is allowed per Qianji semantics).
      if (widget.originalExpenseBizDate != null &&
          d.isNotEmpty &&
          d.compareTo(widget.originalExpenseBizDate!) < 0) {
        setState(
          () =>
              _dialogError = '退款日期不能早于原支出日期（${widget.originalExpenseBizDate}）',
        );
        return;
      }
    }
    final value = _noteCtrl.text.trim();
    final edits = <String, Object?>{
      if (_isAccount) 'name': value else 'note': value,
    };
    if (_isTransaction) {
      final amountCent = _amountCent;
      if (amountCent != null && amountCent > 0) {
        edits['amount_cent'] = amountCent;
      }
      final d = _bizDateCtrl.text.trim();
      if (d.isNotEmpty) {
        edits['biz_date'] = d;
      }
    }
    Navigator.of(context).pop(edits);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return AlertDialog(
      backgroundColor: colors.surfaceCard,
      title: Text(
        widget.saveAsNew ? '修改并另存为新记录' : '编辑草稿并重发',
        style: CashewTypography.drawerTitle(color: colors.ink),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isTransaction) ...[
              InkWell(
                key: const Key('conflict_edit_amount_field'),
                onTap: _pickAmount,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '金额（元）',
                    border: OutlineInputBorder(),
                  ),
                  child: Text(
                    _amountCent == null
                        ? '点击使用自定义键盘输入'
                        : CashewMoneyFormat.formatCents(_amountCent!),
                    style: CashewTypography.body(color: colors.ink),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('conflict_edit_date_field'),
                controller: _bizDateCtrl,
                decoration: const InputDecoration(
                  labelText: '业务日期（YYYY-MM-DD）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              key: const Key('conflict_edit_field'),
              controller: _noteCtrl,
              decoration: InputDecoration(
                labelText: _isAccount ? '账户名称' : '备注',
                border: const OutlineInputBorder(),
              ),
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: 8),
              Text(
                _dialogError!,
                style: CashewTypography.caption(color: colors.expense),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('conflict_edit_confirm_btn'),
          onPressed: _confirm,
          child: const Text('确认重发'),
        ),
      ],
    );
  }
}

/// 白色圆形同步按钮：无文字，使用自绘同步图标；同步中旋转，完成后短暂展示成功/失败结果。
class _SyncActionButton extends StatelessWidget {
  const _SyncActionButton({
    super.key,
    required this.busy,
    required this.outcome,
    required this.spin,
    required this.onTap,
  });

  final bool busy;
  final _SyncOutcome? outcome;
  final Animation<double> spin;
  final VoidCallback? onTap;

  static const Color _brandBlue = Color(0xFF0066F0);

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final Widget glyph;
    if (busy) {
      glyph = RotationTransition(
        turns: spin,
        child: const CashewSyncIcon(size: 20, color: _brandBlue),
      );
    } else if (outcome == _SyncOutcome.success) {
      glyph = Icon(Icons.check_rounded, size: 22, color: colors.income);
    } else if (outcome == _SyncOutcome.failure) {
      glyph = Icon(Icons.close_rounded, size: 22, color: colors.expense);
    } else {
      glyph = const CashewSyncIcon(size: 20, color: _brandBlue);
    }

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: busy ? '正在同步' : '立即同步',
      child: CashewHeaderIconButton.custom(
        size: 42,
        backgroundColor: Colors.white,
        tooltip: busy ? '正在同步' : '立即同步',
        onTap: onTap,
        child: glyph,
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CashewRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  colors: [colors.brandGradientStart, colors.brandGradientEnd],
                )
              : null,
          color: selected ? null : colors.surfaceCard,
          borderRadius: BorderRadius.circular(CashewRadius.pill),
          border: selected ? null : Border.all(color: colors.borderHairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: CashewTypography.cjk(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : colors.ink2,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.24)
                      : colors.brandSoftBg,
                  borderRadius: BorderRadius.circular(CashewRadius.pill),
                ),
                child: Text(
                  '$count',
                  style: CashewTypography.numeric(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : colors.brandText,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CodeBadge extends StatelessWidget {
  const _CodeBadge({required this.code, required this.color});

  final String code;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        code,
        style: CashewTypography.numeric(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _PayloadSummaryBox extends StatelessWidget {
  const _PayloadSummaryBox({
    required this.title,
    required this.map,
    this.emptyText = '无明细',
  });

  final String title;
  final Map<String, dynamic>? map;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final amountCent = (map?['amount_cent'] as num?)?.toInt();
    final name = map?['name']?.toString();
    final note = map?['note']?.toString();
    final bizDate = map?['biz_date']?.toString();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: CashewTypography.captionMedium(color: colors.ink2),
          ),
          const SizedBox(height: 4),
          if (map == null || map!.isEmpty)
            Text(emptyText, style: CashewTypography.caption(color: colors.ink3))
          else ...[
            if (amountCent != null)
              Text(
                CashewMoneyFormat.formatCents(amountCent),
                style: CashewTypography.numeric(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.ink,
                ),
              ),
            if (name != null && name.isNotEmpty)
              Text(
                '名称：$name',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.caption(color: colors.ink),
              ),
            if (note != null && note.isNotEmpty)
              Text(
                '备注：$note',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.caption(color: colors.ink2),
              ),
            if (bizDate != null && bizDate.isNotEmpty)
              Text(
                '日期：$bizDate',
                style: CashewTypography.caption(color: colors.ink3),
              ),
          ],
        ],
      ),
    );
  }
}

class _EmptyCategoryCard extends StatelessWidget {
  const _EmptyCategoryCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewGlassCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 36,
              color: colors.income,
            ),
            const SizedBox(height: 8),
            Text(label, style: CashewTypography.body(color: colors.ink2)),
          ],
        ),
      ),
    );
  }
}

Map<String, dynamic> _tryDecodeMap(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return Map<String, dynamic>.from(decoded);
    }
  } catch (_) {}
  return const {};
}

String _entityLabel(String entityType) => switch (entityType) {
  'account' => '账户',
  'transaction' => '流水',
  'category' => '分类',
  _ => entityType,
};

String _opLabel(String operation) => switch (operation) {
  'create' => '新建',
  'update' => '修改',
  'archive' => '归档',
  'unarchive' => '恢复',
  'delete' => '删除',
  _ => operation,
};
