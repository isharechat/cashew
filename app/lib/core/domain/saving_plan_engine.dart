import '../storage/cashew_database.dart';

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
    var totalSavedActive = 0;
    var cappedSavedSum = 0;
    var targetSumActive = 0;

    for (final plan in plans) {
      if (plan.deletedAt != null) continue;
      final endCap = (plan.endDate != null && plan.endDate!.compareTo(todayBizDate) < 0)
          ? plan.endDate!
          : todayBizDate;

      var savedToday = 0;
      var futureSaved = 0;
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
          savedToday += tx.amountCent;
        } else {
          futureSaved += tx.amountCent;
        }
      }

      final target = plan.targetAmountCent;
      final ratio = target > 0 ? (savedToday / target).clamp(0.0, 1.0) : 0.0;
      final pct = target > 0 ? ((savedToday * 100) / target).round() : 0;
      final achieved = target > 0 && savedToday >= target;

      progressById[plan.id] = SavingPlanProgress(
        planId: plan.id,
        savedAsOfTodayCent: savedToday,
        futureSavedCent: futureSaved,
        targetAmountCent: target,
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

    final overallPct = targetSumActive > 0
        ? ((cappedSavedSum * 100) / targetSumActive).round()
        : 0;

    return SavingPlansOverview(
      totalSavedActiveCent: totalSavedActive,
      overallProgressPercent: overallPct,
      progressByPlanId: progressById,
    );
  }
}
