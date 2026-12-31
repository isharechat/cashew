import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/contracts/contracts.dart';
import '../../core/domain/cashew_clock.dart';
import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import 'category_manage_screen.dart';
import 'ledger_bound_accounts_screen.dart';
import 'ledger_edit_screen.dart';

/// Screen `24 账本详情` (`20:4417`): ledger info card (修改 / 分类管理 /
/// 隐藏账本 switch / 类型 / 创建时间), owner-only actions card (迁移账本 /
/// 清除账单 skeletons — wired in ticket 12 — plus 删除账本 with confirmation),
/// and the members card (member list, role badges, 邀请成员 invite sheet).
class LedgerDetailScreen extends StatefulWidget {
  const LedgerDetailScreen({
    super.key,
    required this.controller,
    required this.ledgerId,
  });

  final CashewAppController controller;
  final String ledgerId;

  @override
  State<LedgerDetailScreen> createState() => _LedgerDetailScreenState();
}

class _LedgerDetailScreenState extends State<LedgerDetailScreen> {
  List<LedgerMemberDto>? _members;
  String? _membersError;
  bool _togglingHidden = false;
  bool _commandBusy = false;

  dynamic get _ledger {
    for (final ledger in widget.controller.ledgers) {
      if (ledger.id == widget.ledgerId) return ledger;
    }
    return null;
  }

  bool get _isOwner => _ledger?.role == 'owner';

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final ctrl = widget.controller;
    final session = ctrl.activeSession;
    if (session == null) return;
    try {
      final response = await ctrl.apiClient.listLedgerMembers(
        session.serverUrl,
        session.accessToken,
        widget.ledgerId,
      );
      if (!mounted) return;
      setState(() {
        _members = response.members;
        _membersError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _membersError = '成员列表加载失败');
    }
  }

  Future<void> _toggleHidden(bool hidden) async {
    setState(() => _togglingHidden = true);
    try {
      await widget.controller.setLedgerHidden(
        ledgerId: widget.ledgerId,
        hidden: hidden,
      );
      if (!mounted) return;
      setState(() => _togglingHidden = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _togglingHidden = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('操作失败，请稍后重试')));
      }
    }
  }

  Future<void> _confirmDelete() async {
    if (_commandBusy) return;
    final ledger = _ledger;
    if (ledger == null) return;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '删除账本',
      message:
          '删除「${ledger.name}」后：账本内全部流水将归档、涉及该账本的转账将解挂、'
          '周期记账任务将暂停。其他成员的账本数据不受影响。此操作不可撤销。',
      confirmLabel: '删除',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed || !mounted) return;

    final ctrl = widget.controller;
    if (ctrl.activeSession == null) return;
    setState(() => _commandBusy = true);
    try {
      final summary = await ctrl.deleteLedgerCommand(ledgerId: widget.ledgerId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已删除账本（归档流水 ${summary.archivedTransactionCount} 笔）'),
        ),
      );
      Navigator.of(context).maybePop();
    } on CashewApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_deleteErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  Future<void> _confirmLeave() async {
    if (_commandBusy) return;
    final ledger = _ledger;
    if (ledger == null) return;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '退出账本',
      message:
          '确认退出「${ledger.name}」？退出后你将不再看到该账本流水，你在该账本中的个人历史记录将转为个人归档流水保留。',
      confirmLabel: '退出账本',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed || !mounted) return;
    setState(() => _commandBusy = true);
    try {
      await widget.controller.leaveLedgerCommand(ledgerId: widget.ledgerId);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已退出「${ledger.name}」')));
      Navigator.of(context).maybePop();
    } on CashewApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  Future<void> _confirmRemoveMember(LedgerMemberDto member) async {
    if (_commandBusy) return;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '移除成员',
      message: '确认将「${member.nickname}」移出该账本？其历史流水在账本内将转为只读归档记录。',
      confirmLabel: '移除',
      tone: CashewConfirmTone.destructive,
    );
    if (!confirmed || !mounted) return;
    setState(() => _commandBusy = true);
    try {
      await widget.controller.removeLedgerMemberCommand(
        ledgerId: widget.ledgerId,
        targetUserId: member.userId,
      );
      if (!mounted) return;
      await _loadMembers();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已移除成员「${member.nickname}」')));
    } on CashewApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  Future<void> _confirmTransferOwnership(LedgerMemberDto member) async {
    if (_commandBusy) return;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '移交创建者',
      message: '确认将账本创建者权限移交给「${member.nickname}」？移交后你将变为普通成员。',
      confirmLabel: '确认移交',
      tone: CashewConfirmTone.warning,
    );
    if (!confirmed || !mounted) return;
    setState(() => _commandBusy = true);
    try {
      await widget.controller.transferLedgerOwnershipCommand(
        ledgerId: widget.ledgerId,
        newOwnerUserId: member.userId,
      );
      if (!mounted) return;
      await _loadMembers();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已将创建者权限移交给「${member.nickname}」')));
    } on CashewApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  static String _deleteErrorMessage(CashewApiException e) {
    switch (e.errorResponse?.errorCode) {
      case CashewErrorCode.authForbidden:
        return '仅创建者可删除账本';
      case CashewErrorCode.ledgerVersionMismatch:
        return '账本信息已更新，请重试';
      default:
        return '删除失败，请稍后重试';
    }
  }

  Future<void> _openInviteSheet() async {
    if (_commandBusy) return;
    final ctrl = widget.controller;
    final session = ctrl.activeSession;
    final ledger = _ledger;
    if (session == null || ledger == null) return;
    setState(() => _commandBusy = true);
    try {
      final response = await ctrl.apiClient.createLedgerInvite(
        session.serverUrl,
        session.accessToken,
        widget.ledgerId,
        CreateLedgerInviteCommandRequest(
          commandId: _newCommandId(),
          syncEpoch: session.syncEpoch,
          membershipEpoch: ledger.membershipEpoch as String,
          expectedLedgerVersion: ledger.ledgerVersion as String,
        ),
      );
      await ctrl.persistLedgerVersion(widget.ledgerId, response.ledgerVersion);
      if (!mounted) return;
      await showCashewBottomSheet<void>(
        context: context,
        builder: (sheetContext) => _InviteCodeSheet(
          code: response.invite.code,
          ledgerName: ledger.name as String,
        ),
      );
      await _loadMembers();
    } on CashewApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.errorResponse?.errorCode == CashewErrorCode.authForbidden
                ? '仅创建者可邀请成员'
                : '生成邀请码失败，请稍后重试',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  Future<void> _confirmMigrate() async {
    if (_commandBusy) return;
    final ctrl = widget.controller;
    final ledger = _ledger;
    if (ledger == null) return;
    final targets = ctrl.ledgers
        .where((l) => l.id != widget.ledgerId && l.role == 'owner')
        .toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先新建另一个本人拥有的账本作为迁移目标')));
      return;
    }
    var selectedTargetId = targets.first.id;
    final pending = ctrl.pendingMigrateCommand(
      widget.ledgerId,
      selectedTargetId,
    );
    Map<String, dynamic>? preview = pending?.previewSnapshot;
    var commandId = pending?.commandId ?? const Uuid().v4();
    var isIdempotentRetry = pending != null;

    if (preview == null) {
      try {
        preview = await ctrl.previewMigrateLedger(
          sourceLedgerId: widget.ledgerId,
          targetLedgerId: selectedTargetId,
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('获取迁移预览失败：$e')));
        return;
      }
    }
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.cashewColors.scrim,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final p = preview!;
          final txCount = p['transaction_count'] ?? 0;
          final createCats = p['categories_to_create_count'] ?? 0;
          final unarchiveCats = p['categories_to_unarchive_count'] ?? 0;
          final transfers = p['operator_transfers_to_repoint_count'] ?? 0;
          final canExec = p['can_execute'] == true;
          return CashewConfirmDialog(
            title: '迁移账本',
            tone: CashewConfirmTone.primary,
            icon: Icons.drive_file_move_outlined,
            warningBanner: isIdempotentRetry
                ? '检测到上次迁移回执未确认，本次将复用原命令号与预览快照进行幂等重试，不会重复执行。'
                : null,
            message: canExec
                ? '将「${ledger.name}」的 $txCount 笔账单迁移至目标账本（自动补齐 $createCats 个分类、恢复 $unarchiveCats 个归档分类、改挂 $transfers 笔个人转账，个人账户净余额不变）：'
                : '该共享账本包含其他成员的有效流水，禁止迁移。',
            body: DropdownButtonFormField<String>(
              initialValue: selectedTargetId,
              items: [
                for (final t in targets)
                  DropdownMenuItem(value: t.id, child: Text(t.name)),
              ],
              onChanged: (v) async {
                if (v == null || v == selectedTargetId) return;
                selectedTargetId = v;
                final nextPending = ctrl.pendingMigrateCommand(
                  widget.ledgerId,
                  v,
                );
                if (nextPending != null) {
                  setDialogState(() {
                    preview = nextPending.previewSnapshot;
                    commandId = nextPending.commandId;
                    isIdempotentRetry = true;
                  });
                  return;
                }
                try {
                  final nextPrev = await ctrl.previewMigrateLedger(
                    sourceLedgerId: widget.ledgerId,
                    targetLedgerId: v,
                  );
                  if (!ctx.mounted) return;
                  setDialogState(() {
                    preview = nextPrev;
                    commandId = const Uuid().v4();
                    isIdempotentRetry = false;
                  });
                } catch (_) {}
              },
            ),
            confirmLabel: isIdempotentRetry ? '幂等重试迁移' : '确认迁移',
            confirmEnabled: canExec,
            onCancel: () => Navigator.of(dialogContext).pop(false),
            onConfirm: () => Navigator.of(dialogContext).pop(true),
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _commandBusy = true);
    try {
      final outcome = await ctrl.migrateLedgerTransactions(
        sourceLedgerId: widget.ledgerId,
        targetLedgerId: selectedTargetId,
        previewSnapshot: preview,
        commandId: commandId,
      );
      if (!mounted) return;
      final msg = outcome.localSynced
          ? '服务端已提交并同步本机：迁移 ${outcome.count} 笔流水，个人账户余额不变'
          : '服务端已提交迁移 ${outcome.count} 笔流水，但本机同步暂未完成（${outcome.syncErrorMessage ?? '请稍后重试同步'}）';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  Future<void> _confirmClearTransactions() async {
    if (_commandBusy) return;
    final ctrl = widget.controller;
    final ledger = _ledger;
    if (ledger == null) return;
    final pending = ctrl.pendingClearCommand(widget.ledgerId);
    Map<String, dynamic> preview;
    final String commandId;
    final bool isIdempotentRetry;
    if (pending != null) {
      preview = pending.previewSnapshot;
      commandId = pending.commandId;
      isIdempotentRetry = true;
    } else {
      try {
        preview = await ctrl.previewClearLedger(widget.ledgerId);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('获取清除预览失败：$e')));
        return;
      }
      commandId = const Uuid().v4();
      isIdempotentRetry = false;
    }
    if (!mounted) return;
    final canExec = preview['can_execute'] == true;
    final txCount = preview['transaction_count'] ?? 0;
    final transfers = preview['detached_transfer_count'] ?? 0;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      title: '清除账单',
      tone: CashewConfirmTone.destructive,
      icon: Icons.cleaning_services_outlined,
      warningBanner: isIdempotentRetry
          ? '检测到上次清除回执未确认，本次将复用原命令号与预览快照进行幂等重试，不会重复执行。'
          : null,
      message: canExec
          ? '确定清空「${ledger.name}」内服务端全部 $txCount 笔账单？\n'
                '账本、分类与成员将保留；关联个人账户余额将随账单清空重新计算，$transfers 笔挂靠的个人转账将自动解绑。此操作不可撤销。'
          : '该共享账本包含其他成员的有效流水，禁止直接清空。',
      confirmLabel: isIdempotentRetry ? '幂等重试清除' : '确认清除',
      confirmEnabled: canExec,
    );
    if (!confirmed || !mounted) return;
    setState(() => _commandBusy = true);
    try {
      final outcome = await ctrl.clearLedgerTransactions(
        widget.ledgerId,
        previewSnapshot: preview,
        commandId: commandId,
      );
      if (!mounted) return;
      final msg = outcome.localSynced
          ? '服务端已提交并同步本机：已清除 ${outcome.count} 笔账单'
          : '服务端已提交清除 ${outcome.count} 笔账单，但本机同步暂未完成（${outcome.syncErrorMessage ?? '请稍后重试同步'}）';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  void _showPermissionsDialog() {
    showCashewHelpSheet(
      context: context,
      title: '账本权限说明',
      items: const [
        CashewHelpItem(
          icon: Icons.admin_panel_settings_outlined,
          title: '创建者（Owner）',
          description: '管理账本设置、分类、成员邀请/移除、迁移/清除/删除账本、CSV 导入导出，以及改删本人流水。',
        ),
        CashewHelpItem(
          icon: Icons.group_outlined,
          title: '成员（Member）',
          description: '查看账本流水与报表（他人私有账户已脱敏）、记账、改删本人流水、对他人支出发起入己账退款、隐藏或主动退出账本。',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final ledger = _ledger;
              if (ledger == null) {
                return const Center(child: Text('账本不存在'));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: CashewBackTitleRow(
                      backKey: const Key('ledger_detail_back_button'),
                      title: '账本详情',
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  Expanded(
                    child: CashewPullToRefresh(
                      controller: ctrl,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                        children: [
                          // Card 1 — Card_LedgerInfo.
                          _DetailCard(
                            children: [
                              if (_isOwner) ...[
                                _ActionRow(
                                  label: '修改',
                                  key: const Key('ledger_detail_edit'),
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => LedgerFormScreen(
                                          controller: ctrl,
                                          ledgerId: widget.ledgerId,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                _Divider(),
                                _ActionRow(
                                  label: '分类管理',
                                  key: const Key('ledger_detail_categories'),
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            CashewCategoryManageScreen(
                                              controller: ctrl,
                                              ledgerId: widget.ledgerId,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                                _Divider(),
                              ],
                              _ActionRow(
                                label:
                                    '绑定账户（${ctrl.boundAccountsForLedger(widget.ledgerId).length}）',
                                key: const Key('ledger_detail_bound_accounts'),
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => LedgerBoundAccountsScreen(
                                        controller: ctrl,
                                        ledgerId: widget.ledgerId,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              _Divider(),
                              _SwitchRow(
                                label: '隐藏账本',
                                hint: '可在 "已隐藏账本" 页面恢复',
                                value: ledger.hiddenAt != null,
                                busy: _togglingHidden,
                                onChanged: _toggleHidden,
                              ),
                              _Divider(),
                              _InfoRow(
                                label: '账本类型',
                                value: _typeLabel(ledger.ledgerType as String),
                              ),
                              _Divider(),
                              _InfoRow(
                                label: '创建时间',
                                value: _formatTimestamp(
                                  ledger.createdAt as String,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Card 2 — Card_LedgerActions (owner-only).
                          if (_isOwner) ...[
                            _DetailCard(
                              children: [
                                _ActionRow(
                                  label: '迁移账本',
                                  key: const Key('ledger_detail_migrate'),
                                  onTap: _confirmMigrate,
                                ),
                                _Divider(),
                                _ActionRow(
                                  label: '清除账单',
                                  key: const Key('ledger_detail_clear'),
                                  onTap: _confirmClearTransactions,
                                ),
                                _Divider(),
                                _ActionRow(
                                  label: '删除账本',
                                  key: const Key('ledger_detail_delete'),
                                  onTap: _confirmDelete,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ] else ...[
                            _DetailCard(
                              children: [
                                _ActionRow(
                                  label: '退出账本',
                                  key: const Key('ledger_detail_leave'),
                                  onTap: _confirmLeave,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                          // Card 3 — Card_Members.
                          _DetailCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            children: [
                              SizedBox(
                                height: 46,
                                child: Row(
                                  children: [
                                    Text(
                                      '账本成员',
                                      style: CashewTypography.detailRow(
                                        color: colors.ink,
                                      ),
                                    ),
                                    const Spacer(),
                                    InkWell(
                                      key: const Key(
                                        'ledger_detail_permissions_help',
                                      ),
                                      onTap: _showPermissionsDialog,
                                      borderRadius: BorderRadius.circular(8),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '账本权限',
                                            style: CashewTypography.caption(
                                              color: colors.ink3,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.help_outline_rounded,
                                            size: 20,
                                            color: colors.ink3,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _Divider(),
                              if (_membersError != null)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _membersError!,
                                          style: CashewTypography.caption(
                                            color: colors.ink3,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: _loadMembers,
                                        child: const Text('重试'),
                                      ),
                                    ],
                                  ),
                                )
                              else if (_members == null)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 18),
                                  child: Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                )
                              else ...[
                                for (final member in _members!)
                                  if (member.status == 'active')
                                    _MemberRow(
                                      nickname:
                                          member.userId ==
                                              ctrl.activeSession?.userId
                                          ? '我'
                                          : member.nickname,
                                      isOwner: member.role == 'owner',
                                      trailing:
                                          _isOwner &&
                                              member.userId !=
                                                  ctrl.activeSession?.userId
                                          ? PopupMenuButton<String>(
                                              key: Key(
                                                'ledger_member_actions_${member.userId}',
                                              ),
                                              icon: Icon(
                                                Icons.more_horiz_rounded,
                                                color: colors.ink3,
                                              ),
                                              onSelected: (action) {
                                                if (action == 'transfer') {
                                                  _confirmTransferOwnership(
                                                    member,
                                                  );
                                                } else if (action == 'remove') {
                                                  _confirmRemoveMember(member);
                                                }
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                  value: 'transfer',
                                                  child: Text('移交创建者'),
                                                ),
                                                PopupMenuItem(
                                                  value: 'remove',
                                                  child: Text('移除成员'),
                                                ),
                                              ],
                                            )
                                          : null,
                                    ),
                                if (_isOwner) ...[
                                  _Divider(),
                                  _InviteRow(
                                    key: const Key('ledger_detail_invite'),
                                    onTap: _openInviteSheet,
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ],
                      ),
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

  static String _typeLabel(String key) {
    for (final type in kCashewLedgerTypes) {
      if (type.key == key) return '${type.label}账本';
    }
    return key;
  }

  static String _formatTimestamp(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final sh = CashewClock.nowShanghai(parsed);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${sh.year}-${two(sh.month)}-${two(sh.day)} '
        '${two(sh.hour)}:${two(sh.minute)}';
  }
}

String _newCommandId() => const Uuid().v4();

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(height: 1, color: colors.divider);
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            Text(label, style: CashewTypography.detailRow(color: colors.ink)),
            const Spacer(),
            Icon(Icons.chevron_right_rounded, size: 16, color: colors.ink3),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Text(label, style: CashewTypography.detailRow(color: colors.ink)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CashewTypography.body(color: colors.ink3),
            ),
          ),
        ],
      ),
    );
  }
}

/// 隐藏账本 row with Figma `Switch` (`48×28, r=14`, brand gradient when ON).
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.busy = false,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return SizedBox(
      height: 70,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: CashewTypography.detailRow(color: colors.ink),
                ),
                const SizedBox(height: 3),
                Text(hint, style: CashewTypography.caption(color: colors.ink3)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Semantics(
              checked: value,
              child: Switch(
                key: const Key('ledger_detail_hide_switch'),
                value: value,
                onChanged: onChanged,
                activeThumbColor: Colors.white,
                activeTrackColor: colors.brandText,
                inactiveTrackColor: colors.borderSubtle,
                inactiveThumbColor: Colors.white,
              ),
            ),
        ],
      ),
    );
  }
}

/// Member row: gradient avatar + nickname + role badge (创建者 / 成员).
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.nickname,
    required this.isOwner,
    this.trailing,
  });

  final String nickname;
  final bool isOwner;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return SizedBox(
      height: 62,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: colors.primaryHorizontalGradient.colors,
              ),
            ),
            child: const Icon(
              Icons.person_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CashewTypography.body(color: colors.ink),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.brandSoftBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    isOwner ? '创建者' : '成员',
                    style: CashewTypography.captionMedium(
                      color: colors.brandText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 邀请成员 row: dashed-style circle `+` affordance.
class _InviteRow extends StatelessWidget {
  const _InviteRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 58,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.surfaceSubtle,
                border: Border.all(color: colors.borderSubtle, width: 1.2),
              ),
              child: Icon(Icons.add_rounded, size: 23, color: colors.ink3),
            ),
            const SizedBox(width: 12),
            Text('邀请成员', style: CashewTypography.detailRow(color: colors.ink)),
          ],
        ),
      ),
    );
  }
}

/// Invite-code sheet showing the freshly generated code with copy action.
class _InviteCodeSheet extends StatelessWidget {
  const _InviteCodeSheet({required this.code, required this.ledgerName});

  final String code;
  final String ledgerName;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '邀请成员加入「$ledgerName」',
      onClose: () => Navigator.of(context).pop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              color: colors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    key: const Key('invite_code_value'),
                    style: CashewTypography.numeric(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('invite_code_copy'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('邀请码已复制')));
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  label: const Text('复制'),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.brandText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '把邀请码发给朋友，对方可在「多账本 → 加入账本」中输入邀请码加入。',
            style: CashewTypography.caption(color: colors.ink3),
          ),
        ],
      ),
    );
  }
}
