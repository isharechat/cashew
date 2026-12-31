import 'package:material_ui/material_ui.dart';

import '../../core/storage/local_preferences_repository.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/category_manage_screen.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../ledgers/ledgers_screen.dart';
import '../saving_plans/saving_plans_screen.dart';
import 'account_security_screen.dart';
import 'app_update_sheet.dart';
import 'csv_import_export_screen.dart';
import 'pending_sync_screen.dart';
import 'recurring_tasks_screen.dart';
import 'registration_invites_screen.dart';
import 'server_settings_sheet.dart';

/// Redesigned `08 我的` matching Figma `12B · Profile · 08 我的 重设计`
/// (`44:13654` Light AA / `44:13754` Dark AA) per `docs/design.md` §3.2.
///
/// The top electric-blue hero card is strictly an informational identity &
/// bookkeeping summary (no duplicate navigation to `账号与安全`); `账号与安全`
/// in the `应用与账号` section is the single entry point.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.controller});

  final CashewAppController controller;

  Future<void> _openThemePicker(BuildContext context) async {
    await showCashewBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final colors = ctx.cashewColors;
        return CashewBottomSheetShell(
          title: '外观主题',
          onClose: () => Navigator.of(ctx).pop(),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (mode, title, subtitle) in const [
                (AppThemePreference.system, '跟随系统', '自动匹配系统浅色 / 深色外观'),
                (AppThemePreference.light, '浅色模式', '苹果电光蓝磨砂玻璃（Light AA）'),
                (AppThemePreference.dark, '深色模式', '低眩光暗色画布（Dark AA）'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: Key('theme_option_${mode.storageKey}'),
                      selected: controller.themePreference == mode,
                      selectedColor: colors.brandText,
                      title: Text(
                        title,
                        style: CashewTypography.cjk(
                          fontSize: 14,
                          fontWeight: controller.themePreference == mode
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: controller.themePreference == mode
                              ? colors.brandText
                              : colors.ink,
                        ),
                      ),
                      subtitle: Text(
                        subtitle,
                        style: CashewTypography.meta(color: colors.ink3),
                      ),
                      trailing: controller.themePreference == mode
                          ? Icon(Icons.check_rounded, color: colors.brandText)
                          : null,
                      onTap: () async {
                        await controller.setThemePreference(mode);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmAndLogout(BuildContext context) async {
    final unsentCount = controller.unsentDraftsCount;
    final confirmed = await showCashewConfirmDialog(
      context: context,
      dialogKey: const Key('logout_confirm_dialog'),
      cancelKey: const Key('logout_cancel_btn'),
      confirmKey: const Key('logout_confirm_btn'),
      title: unsentCount > 0 ? '存在未同步草稿，确认退出？' : '确认退出登录？',
      message: unsentCount > 0
          ? '当前仍有 $unsentCount 条未同步记录或待处理冲突草稿。确认退出将撤销当前会话并彻底清理本地数据与隔离副本，未同步修改将丢失。'
          : '退出后将撤销当前设备会话并清理本地会话与数据副本，随后可重新登录或切换自部署服务器。',
      confirmLabel: '确认退出',
      tone: CashewConfirmTone.destructive,
      icon: Icons.logout_rounded,
    );

    if (confirmed && context.mounted) {
      await controller.logout();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final session = controller.activeSession;
              final nickname = session?.nickname ?? '金小满';
              final email = session?.email ?? '';
              final isAdmin = session?.isAdmin ?? false;
              final usedDays = controller.usedDaysCount;
              final ledgerCount = controller.visibleLedgers.length;
              final txCount = controller.allTransactions
                  .where((t) => t.deletedAt == null)
                  .length;
              final pendingCount = controller.pendingAttentionCount;
              final connectionStatus = controller.activeServerConnectionStatus;
              final connectionTesting =
                  controller.isTestingActiveServerConnection;
              final connectionLabel = connectionTesting
                  ? '检测中'
                  : connectionStatus == null
                  ? '未检测'
                  : connectionStatus.ok
                  ? '连接正常'
                  : '连接异常';
              final connectionColor = connectionTesting
                  ? colors.pending
                  : connectionStatus == null
                  ? colors.ink3
                  : connectionStatus.ok
                  ? colors.income
                  : colors.expense;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final cardBorder = isDark
                  ? Border.all(color: colors.borderHairline, width: 1)
                  : null;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pinned Header: < 我的
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: CashewBackTitleRow(
                      backKey: const Key('profile_back_btn'),
                      title: '我的',
                      titleStyle: CashewTypography.pageTitle(color: colors.ink),
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  Expanded(
                    child: CashewPullToRefresh(
                      controller: controller,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        children: [
                          // Card 1: Electric Blue Profile Hero Card (informational only, no duplicate entry)
                          CashewHeroCard(
                            key: const Key('profile_user_card'),
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                            borderRadius: 20,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 54,
                                      height: 54,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Center(
                                        child: Image.asset(
                                          'assets/profile/cashew.png',
                                          width: 38,
                                          height: 38,
                                          excludeFromSemantics: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  nickname,
                                                  key: const Key(
                                                    'profile_nickname_text',
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: CashewTypography.cjk(
                                                    fontSize: 20,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                    height: 1.3,
                                                  ),
                                                ),
                                              ),
                                              if (isAdmin) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  key: const Key(
                                                    'profile_admin_badge',
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0x4D001947,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.35,
                                                          ),
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '管理员',
                                                    style: CashewTypography.cjk(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          if (email.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              email,
                                              key: const Key(
                                                'profile_email_text',
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: CashewTypography.numeric(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w400,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  height: 1,
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _HeroStatCell(
                                        valueKey: const Key(
                                          'profile_stat_used_days',
                                        ),
                                        value: '$usedDays',
                                        label: '使用天数',
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 24,
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                    ),
                                    Expanded(
                                      child: _HeroStatCell(
                                        valueKey: const Key(
                                          'profile_stat_ledgers',
                                        ),
                                        value: '$ledgerCount',
                                        label: '账本数',
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 24,
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                    ),
                                    Expanded(
                                      child: _HeroStatCell(
                                        valueKey: const Key(
                                          'profile_stat_txns',
                                        ),
                                        value: '$txCount',
                                        label: '记账笔数',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Section: 常用功能
                          const _ProfileSectionLabel('常用功能'),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              border: cardBorder,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowAmbient,
                                  offset: const Offset(0, 4),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _QuickGridItem(
                                    key: const Key('profile_entry_ledgers'),
                                    icon: Icons.menu_book_outlined,
                                    badgeBg: colors.brandSoftBg,
                                    iconColor: colors.brandText,
                                    label: '多账本',
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => CashewLedgersScreen(
                                            controller: controller,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                Expanded(
                                  child: _QuickGridItem(
                                    key: const Key('profile_entry_categories'),
                                    icon: Icons.grid_view_rounded,
                                    badgeBg: colors.incomeSoftBg,
                                    iconColor: colors.income,
                                    label: '分类管理',
                                    onTap: () {
                                      final lid = controller.selectedLedger?.id;
                                      if (lid == null) return;
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              CashewCategoryManageScreen(
                                                controller: controller,
                                                ledgerId: lid,
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                Expanded(
                                  child: _QuickGridItem(
                                    key: const Key(
                                      'profile_entry_saving_plans',
                                    ),
                                    icon: Icons.eco_outlined,
                                    badgeBg: colors.pendingSoftBg,
                                    iconColor: colors.pending,
                                    label: '存钱计划',
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => SavingPlansScreen(
                                            controller: controller,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                Expanded(
                                  child: _QuickGridItem(
                                    key: const Key('profile_entry_recurring'),
                                    icon: Icons.repeat_rounded,
                                    badgeBg: colors.transferSoftBg,
                                    iconColor: colors.transfer,
                                    label: '周期记账',
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => RecurringTasksScreen(
                                            controller: controller,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Section: 数据与同步
                          const _ProfileSectionLabel('数据与同步'),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              border: cardBorder,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowAmbient,
                                  offset: const Offset(0, 4),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                _ProfileMenuRow(
                                  key: const Key('profile_row_pending_sync'),
                                  iconBg: const Color(0xFFF59E0B),
                                  icon: Icons.cloud_outlined,
                                  title: '同步待处理',
                                  trailing: pendingCount > 0
                                      ? Container(
                                          key: const Key(
                                            'profile_pending_badge',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.pendingSoftBg,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            '$pendingCount',
                                            style: CashewTypography.numeric(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: colors.pending,
                                            ),
                                          ),
                                        )
                                      : null,
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PendingSyncScreen(
                                          controller: controller,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                Container(height: 1, color: colors.divider),
                                _ProfileMenuRow(
                                  key: const Key('profile_row_csv'),
                                  iconBg: const Color(0xFF10B981),
                                  icon: Icons.description_outlined,
                                  title: 'CSV 导入导出',
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => CsvImportExportScreen(
                                          controller: controller,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Section: 应用与账号
                          const _ProfileSectionLabel('应用与账号'),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              border: cardBorder,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowAmbient,
                                  offset: const Offset(0, 4),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                _ProfileMenuRow(
                                  key: const Key('profile_row_security'),
                                  iconBg: isDark
                                      ? colors.brandGradientStart
                                      : colors.brandText,
                                  icon: Icons.shield_outlined,
                                  title: '账号与安全',
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => AccountSecurityScreen(
                                          controller: controller,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                Container(height: 1, color: colors.divider),
                                _ProfileMenuRow(
                                  key: const Key('profile_row_theme'),
                                  iconBg: const Color(0xFF6366F1),
                                  icon: Icons.contrast_rounded,
                                  title: '外观主题',
                                  trailing: Text(
                                    controller.themePreference.label,
                                    style: CashewTypography.body(
                                      color: colors.ink3,
                                    ),
                                  ),
                                  onTap: () => _openThemePicker(context),
                                ),
                                Container(height: 1, color: colors.divider),
                                _ProfileMenuRow(
                                  key: const Key('profile_row_server'),
                                  iconBg: const Color(0xFF0EA5E9),
                                  icon: Icons.dns_outlined,
                                  title: '服务器设置',
                                  trailing: Text(
                                    connectionLabel,
                                    key: const Key(
                                      'profile_server_connection_status',
                                    ),
                                    style: CashewTypography.labelMedium(
                                      color: connectionColor,
                                    ),
                                  ),
                                  onTap: () =>
                                      ServerSettingsSheet.showForController(
                                        context,
                                        controller,
                                      ),
                                ),
                                Container(height: 1, color: colors.divider),
                                _ProfileMenuRow(
                                  key: const Key('profile_row_app_update'),
                                  iconBg: const Color(0xFF2563EB),
                                  icon: Icons.file_upload_outlined,
                                  title: '版本与更新',
                                  onTap: () =>
                                      AppUpdateSheet.show(context, controller),
                                ),
                              ],
                            ),
                          ),
                          if (isAdmin) ...[
                            const SizedBox(height: 16),
                            const _ProfileSectionLabel('管理员'),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceCard,
                                borderRadius: BorderRadius.circular(
                                  CashewRadius.card,
                                ),
                                border: cardBorder,
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.shadowAmbient,
                                    offset: const Offset(0, 4),
                                    blurRadius: 14,
                                  ),
                                ],
                              ),
                              child: _ProfileMenuRow(
                                key: const Key(
                                  'profile_row_registration_invites',
                                ),
                                iconBg: const Color(0xFF7C3AED),
                                icon: Icons.confirmation_number_outlined,
                                title: '注册邀请码',
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => RegistrationInvitesScreen(
                                        controller: controller,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          Material(
                            color: colors.surfaceCard,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              side: BorderSide(
                                color: isDark
                                    ? const Color(0xFF5C252C)
                                    : const Color(0xFFF5C2C7),
                                width: 1,
                              ),
                            ),
                            child: InkWell(
                              key: const Key('profile_logout_btn'),
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              onTap: () => _confirmAndLogout(context),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 52,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '退出登录',
                                      style: CashewTypography.cjk(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: colors.expense,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
}

class _HeroStatCell extends StatelessWidget {
  const _HeroStatCell({
    required this.valueKey,
    required this.value,
    required this.label,
  });

  final Key valueKey;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              key: valueKey,
              maxLines: 1,
              style: CashewTypography.numeric(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CashewTypography.cjk(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSectionLabel extends StatelessWidget {
  const _ProfileSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: CashewTypography.cjk(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: context.cashewColors.ink3,
        ),
      ),
    );
  }
}

class _QuickGridItem extends StatelessWidget {
  const _QuickGridItem({
    super.key,
    required this.icon,
    required this.badgeBg,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color badgeBg;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, size: 22, color: iconColor),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CashewTypography.captionMedium(color: colors.ink),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    super.key,
    required this.iconBg,
    required this.icon,
    required this.title,
    this.trailing,
    required this.onTap,
  });

  final Color iconBg;
  final IconData icon;
  final String title;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 58,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: CashewTypography.detailRow(color: colors.ink),
              ),
            ),
            if (trailing != null) ...[trailing!, const SizedBox(width: 6)],
            Icon(Icons.chevron_right_rounded, size: 17, color: colors.ink3),
          ],
        ),
      ),
    );
  }
}
