import '../storage/cashew_database.dart';
import 'account_balance_engine.dart';

/// Pure Dart saving plan progress & per-plan capped overall progress engine (`docs/design.md` §10).
class SavingPlanInput {
  const SavingPlanInput({
    required this.id,
    required this.name,
    required this.icon,
    required this.targetAmountCent,
    this.accountId,
    required this.startDate,
    this.endDate,
    required this.status, // 'active' | 'archived'
    this.deletedAt,
  });

  final String id;
  final String name;
  final String icon;
  final int targetAmountCent;
  final String? accountId;
  final String startDate;
  final String? endDate;
  final String status;
  final String? deletedAt;
}

class SavingPlanProgress {
  const SavingPlanProgress({
    required this.planId,
    required this.savedAsOfTodayCent,
    required this.futureSavedCent,
    required this.targetAmountCent,
    required this.barRatio,
    required this.percentDisplay,
    required this.isAchieved,
    required this.linkedTransactions,
  });

  final String planId;
  final int savedAsOfTodayCent;
  final int futureSavedCent;
  final int targetAmountCent;
  final double barRatio; // 0.0..1.0
  final int percentDisplay;
  final bool isAchieved;
  final List<LocalTransaction> linkedTransactions;
}

class SavingPlansOverview {
  const SavingPlansOverview({
    required this.totalSavedActiveCent,
    required this.overallProgressPercent,
    required this.progressByPlanId,
  });

  final int totalSavedActiveCent;
  final int overallProgressPercent;
  final Map<String, SavingPlanProgress> progressByPlanId;
}

abstract final class SavingPlanEngine {
  static SavingPlansOverview compute({
    required List<SavingPlanInput> plans,
    required List<LocalTransaction> allTransactions,
    required String todayBizDate,
  }) {
    final progressById = <String, SavingPlanProgress>{};
    var totalSavedActive = BigInt.zero;
    var cappedSavedSum = BigInt.zero;
    var targetSumActive = BigInt.zero;

    for (final plan in plans) {
      if (plan.deletedAt != null) continue;
      final endCap =
          (plan.endDate != null && plan.endDate!.compareTo(todayBizDate) < 0)
          ? plan.endDate!
          : todayBizDate;

      var savedToday = BigInt.zero;
      var futureSaved = BigInt.zero;
      final linked = <LocalTransaction>[];

      for (final tx in allTransactions) {
        if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
          continue;
        }
        if (tx.savingPlanId != plan.id) continue;
        if (tx.type != 'income' && tx.type != 'transfer') continue;
        if (tx.bizDate.compareTo(plan.startDate) < 0) continue;
        if (plan.endDate != null && tx.bizDate.compareTo(plan.endDate!) > 0) {
          continue;
        }

        linked.add(tx);
        if (tx.bizDate.compareTo(endCap) <= 0) {
          savedToday += BigInt.from(tx.amountCent);
        } else {
          futureSaved += BigInt.from(tx.amountCent);
        }
      }

      final target = BigInt.from(plan.targetAmountCent);
      final achieved = target > BigInt.zero && savedToday >= target;
      final ratio = target > BigInt.zero
          ? (savedToday.toDouble() / target.toDouble()).clamp(0.0, 1.0)
          : 0.0;
      var pct = target > BigInt.zero
          ? ((savedToday.toDouble() * 100.0) / target.toDouble()).round()
          : 0;
      if (!achieved && pct >= 100) {
        pct = 99;
      }

      progressById[plan.id] = SavingPlanProgress(
        planId: plan.id,
        savedAsOfTodayCent: AccountBalanceOverflow.checkedCents(savedToday),
        futureSavedCent: AccountBalanceOverflow.checkedCents(futureSaved),
        targetAmountCent: plan.targetAmountCent,
        barRatio: ratio,
        percentDisplay: pct,
        isAchieved: achieved,
        linkedTransactions: linked,
      );

      if (plan.status == 'active') {
        totalSavedActive += savedToday;
        cappedSavedSum += savedToday > target ? target : savedToday;
        targetSumActive += target;
      }
    }

    var overallPct = targetSumActive > BigInt.zero
        ? ((cappedSavedSum.toDouble() * 100.0) / targetSumActive.toDouble())
              .round()
        : 0;
    if (cappedSavedSum < targetSumActive && overallPct >= 100) {
      overallPct = 99;
    }

    return SavingPlansOverview(
      totalSavedActiveCent: AccountBalanceOverflow.checkedCents(
        totalSavedActive,
      ),
      overallProgressPercent: overallPct,
      progressByPlanId: progressById,
    );
  }
}
