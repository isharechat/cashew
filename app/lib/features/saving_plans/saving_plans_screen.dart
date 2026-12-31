import 'package:material_ui/material_ui.dart';

import '../../core/domain/category_icon_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/domain/saving_plan_engine.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../transactions/record_picker_sheets.dart';
import '../transactions/record_transaction_screen.dart';

part 'saving_plan_form.dart';

/// Figma 07 (3:971). Only the plan list scrolls under the navigation bar.
class SavingPlansScreen extends StatefulWidget {
  const SavingPlansScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<SavingPlansScreen> createState() => _SavingPlansScreenState();
}

class _SavingPlansScreenState extends State<SavingPlansScreen> {
  bool _archivedExpanded = false;

  Future<void> _openPlanForm([LocalSavingPlan? existing]) async {
    final archived = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _SavingPlanForm(controller: widget.controller, existing: existing),
      ),
    );
    if (mounted && archived == true) setState(() => _archivedExpanded = true);
  }

  Future<void> _depositToPlan(LocalSavingPlan plan) async {
    if (!widget.controller.accounts.any(
      (a) =>
          a.id == plan.accountId && a.archivedAt == null && a.deletedAt == null,
    )) {
      await _openPlanForm(plan);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordTransactionScreen(
          controller: widget.controller,
          initialType: 'transfer',
          initialSavingPlanId: plan.id,
          initialToAccountId: plan.accountId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    return CashewTaskPage(
      backKey: const Key('saving_plans_back_btn'),
      createKey: const Key('saving_plans_create_btn'),
      title: '存钱计划',
      onCreate: _openPlanForm,
      child: ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) {
          final overview = ctrl.savingPlansOverview;
          final active = ctrl.savingPlans
              .where((p) => p.status == 'active')
              .toList();
          final archived = ctrl.savingPlans
              .where((p) => p.status == 'archived')
              .toList();
          final accounts = {for (final a in ctrl.accounts) a.id: a.name};
          return CashewPullToRefresh(
            controller: ctrl,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                _PlanSummary(overview: overview),
                if (active.isEmpty) ...[
                  const SizedBox(height: 10),
                  CashewGlassCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 28,
                      horizontal: 18,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.savings_outlined,
                          size: 38,
                          color: colors.ink3,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '还没有进行中的存钱计划',
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '点击右上角「+ 新建」，设定你的第一个储蓄目标',
                          textAlign: TextAlign.center,
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ),
                  ),
                ],
                for (final plan in active) ...[
                  const SizedBox(height: 10),
                  _SavingPlanCard(
                    plan: plan,
                    progress: overview.progressByPlanId[plan.id]!,
                    accountName: accounts[plan.accountId],
                    onTapCard: () => _openPlanForm(plan),
                    onDeposit: () => _depositToPlan(plan),
                  ),
                ],
                const SizedBox(height: 10),
                CashewGlassCard(
                  borderRadius: 14,
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    key: const Key('saving_plans_archived_toggle'),
                    onTap: () =>
                        setState(() => _archivedExpanded = !_archivedExpanded),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '已归档计划 (${archived.length})',
                              style: CashewTypography.labelMedium(
                                color: colors.ink2,
                              ),
                            ),
                          ),
                          Icon(
                            _archivedExpanded
                                ? Icons.arrow_drop_up_rounded
                                : Icons.arrow_drop_down_rounded,
                            size: 16,
                            color: colors.ink2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_archivedExpanded && archived.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  CashewFormCard(
                    children: [
                      for (final plan in archived)
                        InkWell(
                          onTap: () => _openPlanForm(plan),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 56),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    plan.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: CashewTypography.billTitle(
                                      color: colors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      CashewMoneyFormat.formatCents(
                                        plan.targetAmountCent,
                                      ),
                                      style: CashewTypography.billAmount(
                                        color: colors.ink2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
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

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.overview});
  final SavingPlansOverview overview;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    Widget metric(String label, String value, String key, Color color) =>
        Expanded(
          child: Column(
            children: [
              Text(label, style: CashewTypography.caption(color: colors.ink2)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  key: Key(key),
                  style: CashewTypography.numeric(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        );
    return CashewGlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          metric(
            '累计已存入',
            CashewMoneyFormat.formatCents(overview.totalSavedActiveCent),
            'saving_plans_total_saved',
            colors.ink,
          ),
          Container(width: 1, height: 36, color: colors.divider),
          metric(
            '总体进度',
            '${overview.overallProgressPercent}%',
            'saving_plans_overall_progress',
            colors.brandText,
          ),
        ],
      ),
    );
  }
}

class _SavingPlanCard extends StatelessWidget {
  const _SavingPlanCard({
    required this.plan,
    required this.progress,
    required this.accountName,
    required this.onTapCard,
    required this.onDeposit,
  });

  final LocalSavingPlan plan;
  final SavingPlanProgress progress;
  final String? accountName;
  final VoidCallback onTapCard;
  final VoidCallback onDeposit;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final achieved = progress.isAchieved;
    final futureCent = progress.futureSavedCent;
    return CashewGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('saving_plan_card_${plan.id}'),
            onTap: onTapCard,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: achieved
                        ? colors.incomeSoftBg
                        : colors.brandSoftBg,
                    child: Icon(
                      CategoryIconCatalog.savingPlanIcon(plan.icon),
                      size: 19,
                      color: achieved ? colors.income : colors.brandText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.primaryButton(
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          accountName ?? '请先绑定账户',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.meta(color: colors.ink2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (achieved)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.incomeSoftBg,
                        borderRadius: BorderRadius.circular(CashewRadius.pill),
                      ),
                      child: Text(
                        '已达标',
                        style: CashewTypography.captionMedium(
                          color: colors.income,
                        ),
                      ),
                    )
                  else
                    Text(
                      '${progress.percentDisplay}%',
                      style: CashewTypography.numeric(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.brandText,
                      ),
                    ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colors.ink3,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 6,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  CashewMoneyFormat.formatCents(progress.savedAsOfTodayCent),
                  style: CashewTypography.numeric(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.22,
                    color: achieved ? colors.income : colors.ink,
                  ),
                ),
              ),
              Text(
                '目标 ${CashewMoneyFormat.formatCents(plan.targetAmountCent)}',
                style: CashewTypography.caption(color: colors.ink2),
              ),
            ],
          ),
          if (futureCent > 0) ...[
            const SizedBox(height: 4),
            Text(
              '含未来日期预约存入 ${CashewMoneyFormat.formatCents(futureCent)}（暂不计入当前进度）',
              style: CashewTypography.caption(color: colors.pending),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: colors.divider,
              borderRadius: BorderRadius.circular(4),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress.barRatio,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: achieved ? const Color(0xFF10B981) : null,
                  gradient: achieved
                      ? null
                      : LinearGradient(
                          colors: [colors.brandIcon, const Color(0xFF34C7FA)],
                        ),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: achieved ? colors.surfaceMuted : colors.brandSoftBg,
            borderRadius: BorderRadius.circular(11),
            child: InkWell(
              key: Key('saving_plan_deposit_${plan.id}'),
              onTap: onDeposit,
              borderRadius: BorderRadius.circular(11),
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                alignment: Alignment.center,
                child: Text(
                  '+ 存入一笔',
                  style: CashewTypography.labelMedium(
                    color: achieved ? colors.inkLabel : colors.brandText,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
