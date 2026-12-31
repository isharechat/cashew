import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/domain/cashew_clock.dart';
import '../../core/domain/money_format.dart';
import '../../core/network/network.dart';
import '../../core/storage/storage.dart';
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

class _PendingSyncScreenState extends State<PendingSyncScreen> {
  PendingSyncCategory _selectedCategory = PendingSyncCategory.businessConflict;
  String? _busyKey;
  String? _feedback;

  Future<void> _runAction(String key, Future<void> Function() action) async {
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
    final decoded = _tryDecodeMap(draft.localPayloadJson);
    final isAccount = draft.entityType == 'account';
    final isTransaction = draft.entityType == 'transaction';
    final noteCtrl = TextEditingController(
      text: (decoded['note'] ?? decoded['name'] ?? '').toString(),
    );
    final origCent = decoded['amount_cent'] is int
        ? decoded['amount_cent'] as int
        : int.tryParse('${decoded['amount_cent'] ?? ''}');
    final amountCtrl = TextEditingController(
      text: origCent != null ? (origCent / 100.0).toStringAsFixed(2) : '',
    );
    final bizDateCtrl = TextEditingController(
      text: (decoded['biz_date'] ?? '').toString(),
    );
    String? dialogError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: colors.surfaceCard,
            title: Text(
              saveAsNew ? '修改并另存为新记录' : '编辑草稿并重发',
              style: CashewTypography.drawerTitle(color: colors.ink),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isTransaction) ...[
                    TextField(
                      key: const Key('conflict_edit_amount_field'),
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: '金额（元）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('conflict_edit_date_field'),
                      controller: bizDateCtrl,
                      decoration: const InputDecoration(
                        labelText: '业务日期（YYYY-MM-DD）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    key: const Key('conflict_edit_field'),
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: isAccount ? '账户名称' : '备注',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      dialogError!,
                      style: CashewTypography.caption(color: colors.expense),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                key: const Key('conflict_edit_confirm_btn'),
                onPressed: () {
                  if (isTransaction) {
                    final parsedAmt = _parsePositiveCents(
                      amountCtrl.text.trim(),
                    );
                    if (amountCtrl.text.trim().isNotEmpty &&
                        (parsedAmt == null ||
                            parsedAmt <= 0 ||
                            parsedAmt > 99999999999)) {
                      setDialogState(
                        () => dialogError = '金额须在 ¥0.01 至 ¥999,999,999.99 之间',
                      );
                      return;
                    }
                    final d = bizDateCtrl.text.trim();
                    if (d.isNotEmpty && !CashewClock.isValidRealIsoDate(d)) {
                      setDialogState(
                        () => dialogError = '日期无效（须为真实公历日期 YYYY-MM-DD）',
                      );
                      return;
                    }
                    // Validate refund headroom & date >= original when resolving refund drafts
                    if (decoded['type']?.toString() == 'refund' &&
                        decoded['original_transaction_id'] != null) {
                      final origId = decoded['original_transaction_id']
                          .toString();
                      final orig = widget.controller.allTransactions
                          .where((t) => t.id == origId && t.deletedAt == null)
                          .firstOrNull;
                      if (orig != null) {
                        if (d.isNotEmpty && d.compareTo(orig.bizDate) < 0) {
                          setDialogState(
                            () =>
                                dialogError = '退款日期不能早于原支出日期（${orig.bizDate}）',
                          );
                          return;
                        }
                        if (parsedAmt != null) {
                          var otherRefunds = 0;
                          for (final t in widget.controller.allTransactions) {
                            if (t.deletedAt == null &&
                                t.type == 'refund' &&
                                t.originalTransactionId == origId &&
                                t.id != draft.entityId) {
                              otherRefunds += t.amountCent;
                            }
                          }
                          final remaining = orig.amountCent - otherRefunds;
                          if (parsedAmt > remaining) {
                            setDialogState(
                              () => dialogError =
                                  '退款金额超过剩余可退额度（${CashewMoneyFormat.formatCents(remaining > 0 ? remaining : 0)}）',
                            );
                            return;
                          }
                        }
                      }
                    }
                  }
                  Navigator.of(ctx).pop(true);
                },
                child: const Text('确认重发'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed == true && mounted) {
      final value = noteCtrl.text.trim();
      final edits = <String, Object?>{
        if (isAccount) 'name': value else 'note': value,
      };
      if (isTransaction) {
        final parsedAmt = _parsePositiveCents(amountCtrl.text.trim());
        if (parsedAmt != null && parsedAmt > 0) {
          edits['amount_cent'] = parsedAmt;
        }
        final d = bizDateCtrl.text.trim();
        if (d.isNotEmpty) {
          edits['biz_date'] = d;
        }
      }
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
    noteCtrl.dispose();
    amountCtrl.dispose();
    bizDateCtrl.dispose();
  }

  int? _parsePositiveCents(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
    if (m == null) return null;
    final yuan = int.parse(m.group(1)!);
    final dec = (m.group(2) ?? '').padRight(2, '0');
    return yuan * 100 + int.parse(dec);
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
                      trailing: TextButton.icon(
                        key: const Key('pending_sync_retry_all_btn'),
                        onPressed: ctrl.isSyncing ? null : ctrl.syncNow,
                        icon: Icon(
                          Icons.sync_rounded,
                          size: 21,
                          color: colors.brandText,
                        ),
                        label: Text(
                          ctrl.isSyncing ? '同步中' : '立即同步',
                          style: CashewTypography.captionMedium(
                            color: colors.brandText,
                          ),
                        ),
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
    required this.onKeepServer,
    required this.onKeepLocal,
    required this.onSaveAsNew,
    required this.onEditAndRetry,
    required this.onDiscard,
  });

  final SyncConflictDraft draft;
  final bool busy;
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
                onPressed: busy ? null : onDiscard,
                child: const Text('放弃对账草稿'),
              ),
            )
          else if (isTombstone)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: Key('conflict_discard_${draft.draftId}'),
                    onPressed: busy ? null : onDiscard,
                    child: const Text('放弃修改'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_save_new_${draft.draftId}'),
                    label: '另存为新记录',
                    isLoading: busy,
                    onPressed: onSaveAsNew,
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
                    onPressed: busy ? null : onDiscard,
                    child: const Text('放弃草稿'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_save_new_${draft.draftId}'),
                    label: '另存为新记录',
                    isLoading: busy,
                    onPressed: onSaveAsNew,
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
                    onPressed: busy ? null : onKeepServer,
                    child: const Text('保留服务端'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_keep_local_${draft.draftId}'),
                    label: '保留本地',
                    isLoading: busy,
                    onPressed: onKeepLocal,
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
                    onPressed: busy ? null : onDiscard,
                    child: const Text('放弃'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CashewPrimaryButton(
                    key: Key('conflict_edit_retry_${draft.draftId}'),
                    label: '编辑重发',
                    isLoading: busy,
                    onPressed: onEditAndRetry,
                  ),
                ),
              ],
            ),
        ],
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
