import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/ledger_bound_accounts_screen.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../transactions/record_picker_sheets.dart';

part 'recurring_task_form.dart';

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];
const _frequencies = {
  'daily': '每日',
  'weekly': '每周',
  'monthly': '每月',
  'yearly': '每年',
};

/// Figma 29. The server owns the generation cursor and actual postings.
class RecurringTasksScreen extends StatefulWidget {
  const RecurringTasksScreen({super.key, required this.controller});
  final CashewAppController controller;

  @override
  State<RecurringTasksScreen> createState() => _RecurringTasksScreenState();
}

class _RecurringTasksScreenState extends State<RecurringTasksScreen> {
  final Set<String> _togglingIds = <String>{};

  CashewAppController get controller => widget.controller;

  void _edit(BuildContext context, [RecurringTaskDto? task]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _RecurringTaskForm(controller: controller, existing: task),
      ),
    );
  }

  Future<void> _toggleTask(RecurringTaskDto task, bool value) async {
    if (_togglingIds.contains(task.id)) return;
    setState(() => _togglingIds.add(task.id));
    try {
      await controller.toggleRecurringTask(task.id, value);
    } on AccountStorageException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _togglingIds.remove(task.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    Widget metric(String label, int count, Color color) => Expanded(
      child: Column(
        children: [
          Text(label, style: CashewTypography.caption(color: colors.ink2)),
          const SizedBox(height: 3),
          Text(
            '$count',
            style: CashewTypography.numeric(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: color,
            ),
          ),
        ],
      ),
    );
    return CashewTaskPage(
      title: '周期记账',
      backKey: const Key('recurring_back_btn'),
      trailing: CashewHeaderIconButton(
        key: const Key('recurring_create_btn'),
        icon: Icons.add_rounded,
        tooltip: '新建周期任务',
        backgroundColor: colors.surfaceCard,
        iconColor: colors.ink,
        onTap: () => _edit(context),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final tasks = controller.recurringTasks.toList()
            ..sort(
              (a, b) => a.enabled == b.enabled
                  ? a.name.compareTo(b.name)
                  : a.enabled
                  ? -1
                  : 1,
            );
          final enabled = tasks.where((t) => t.enabled).length;
          final ledgers = {for (final l in controller.ledgers) l.id: l.name};
          return CashewPullToRefresh(
            controller: controller,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              children: [
                CashewGlassCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      metric('启用中', enabled, colors.brandText),
                      Container(width: 1, height: 36, color: colors.divider),
                      metric('已暂停', tasks.length - enabled, colors.ink),
                    ],
                  ),
                ),
                if (tasks.isEmpty) ...[
                  const SizedBox(height: 10),
                  CashewGlassCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 28,
                      horizontal: 18,
                    ),
                    child: Center(
                      child: Text(
                        '还没有周期记账任务',
                        style: CashewTypography.drawerTitle(color: colors.ink),
                      ),
                    ),
                  ),
                ],
                for (final task in tasks) ...[
                  const SizedBox(height: 10),
                  _TaskCard(
                    key: Key('recurring_task_${task.id}'),
                    task: task,
                    account:
                        controller.displayAccountName(
                          task.txnTemplate.accountId,
                          ledgerId: task.ledgerId,
                        ) ??
                        '账户不可用',
                    destination: controller.displayAccountName(
                      task.txnTemplate.toAccountId,
                      ledgerId: task.ledgerId,
                    ),
                    ledger: ledgers[task.ledgerId] ?? task.detachedLedgerName,
                    onEdit: () => _edit(context, task),
                    onToggle: _togglingIds.contains(task.id)
                        ? null
                        : (value) => _toggleTask(task, value),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    super.key,
    required this.task,
    required this.account,
    required this.destination,
    required this.ledger,
    required this.onEdit,
    required this.onToggle,
  });
  final RecurringTaskDto task;
  final String account;
  final String? destination;
  final String? ledger;
  final VoidCallback onEdit;
  final ValueChanged<bool>? onToggle;

  String get _schedule {
    final rule = task.rule;
    final base = switch (rule.frequency) {
      'weekly' => '每周${_weekdays[(rule.dayOfWeek ?? 1) - 1]}',
      'monthly' => '每月 ${rule.dayOfMonth ?? 1} 日',
      'yearly' => '每年 ${rule.monthOfYear ?? 1} 月 ${rule.dayOfYearMonth ?? 1} 日',
      _ => '每日',
    };
    return '$base ${rule.executionTime}';
  }

  String? get _reason => switch (task.pausedReason) {
    null || 'manual_pause' => null,
    'category_archived' => '分类已归档',
    'account_archived' => '账户已归档',
    'account_unbound' => '账户已解绑',
    'ledger_deleted' => '账本已删除',
    'ledger_migrated' => '账本已迁移',
    'ledger_revoked' => '成员资格已失效',
    _ => '请检查任务配置',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final template = task.txnTemplate;
    final (title, icon, tint) = switch (template.type) {
      'income' => ('收入', Icons.south_west_rounded, colors.income),
      'transfer' => ('转账', Icons.swap_horiz_rounded, colors.transfer),
      _ => ('支出', Icons.north_east_rounded, colors.expense),
    };
    final route = template.type == 'transfer'
        ? '${ledger ?? '账本不可用'} · $account → ${destination ?? '账户不可用'}'
        : '${ledger ?? '账本不可用'} · $account';
    final start = CashewDateRangeFields.display(task.startDate);
    final range = task.endDate == null
        ? '$start起 · 长期有效'
        : '$start 至 ${CashewDateRangeFields.display(task.endDate!)}';
    return CashewGlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: InkWell(
        onTap: onEdit,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: colors.keypadDock,
                  child: Icon(icon, size: 19, color: colors.ink2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.primaryButton(
                          color: colors.ink,
                        ),
                      ),
                      Text(
                        '$title · $_schedule',
                        style: CashewTypography.meta(color: colors.ink2),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  label: '${task.name}启用状态',
                  child: Switch.adaptive(
                    value: task.enabled,
                    activeTrackColor: colors.brandGradientStart,
                    onChanged: onToggle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              runSpacing: 4,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    CashewMoneyFormat.formatCents(template.amountCent),
                    style: CashewTypography.cardAmount(color: tint),
                  ),
                ),
                Text(
                  route,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CashewTypography.caption(color: colors.ink2),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              range,
              textAlign: TextAlign.right,
              style: CashewTypography.caption(color: colors.ink2),
            ),
            if (_reason case final reason?)
              Text(
                '已自动暂停：$reason',
                style: CashewTypography.captionMedium(color: colors.pending),
              ),
          ],
        ),
      ),
    );
  }
}
