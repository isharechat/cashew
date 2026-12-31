import 'package:material_ui/material_ui.dart';

import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import 'app_update_sheet.dart';

/// 1:1 Figma restoration of `27 服务器设置 · 底部弹窗` (`3:120` / `20:4612`).
///
/// Per docs/design.md §2, §3.2 & §15:
/// Once logged in, server URL is strictly READ-ONLY (no hot-switching server
/// address; ClearIcon & Save button are omitted), with sync status badge,
/// live `/api/v1/meta` `测试连接`, and explicit logout guidance for switching servers.
class ServerSettingsSheet extends StatefulWidget {
  const ServerSettingsSheet({
    super.key,
    required this.serverUrl,
    required this.syncStatusLabel,
    required this.syncStatusTone,
    required this.onTestConnection,
    this.initialCompatibilityResult,
    this.onCheckForUpdate,
  });

  final String serverUrl;
  final String syncStatusLabel;
  final ServerSyncStatusTone syncStatusTone;
  final Future<ServerConnectionResult> Function() onTestConnection;
  final ServerConnectionResult? initialCompatibilityResult;
  final VoidCallback? onCheckForUpdate;

  static Future<void> showForController(
    BuildContext context,
    CashewAppController controller,
  ) {
    final session = controller.activeSession;
    final status = controller.syncStatusSummary;
    final result = controller.lastSyncResult;
    final tone = switch (status.tone) {
      'error' => ServerSyncStatusTone.error,
      'pending' => ServerSyncStatusTone.pending,
      _ => ServerSyncStatusTone.synced,
    };

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (sheetContext) => ServerSettingsSheet(
        serverUrl: session?.serverUrl ?? '',
        syncStatusLabel: status.label,
        syncStatusTone: tone,
        onTestConnection: controller.testActiveServerConnection,
        initialCompatibilityResult: result?.compatibilityIssue == null
            ? null
            : (
                ok: false,
                message: result!.errorMessage!,
                issue: result.compatibilityIssue,
              ),
        onCheckForUpdate: () => AppUpdateSheet.show(
          sheetContext,
          controller,
          checkImmediately: true,
        ),
      ),
    );
  }

  @override
  State<ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

enum ServerSyncStatusTone { synced, pending, error }

class _ServerSettingsSheetState extends State<ServerSettingsSheet> {
  bool _isTesting = false;
  ServerConnectionResult? _testResult;

  @override
  void initState() {
    super.initState();
    _testResult = widget.initialCompatibilityResult;
  }

  Future<void> _handleTestConnection() async {
    if (_isTesting) return;
    setState(() {
      _isTesting = true;
      _testResult = null;
    });
    final res = await widget.onTestConnection();
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testResult = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final (badgeBg, badgeFg) = switch (widget.syncStatusTone) {
      ServerSyncStatusTone.synced => (colors.incomeSoftBg, colors.income),
      ServerSyncStatusTone.pending => (colors.pendingSoftBg, colors.pending),
      ServerSyncStatusTone.error => (colors.expenseSoftBg, colors.expense),
    };

    return Container(
      key: const Key('server_settings_sheet'),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.keypadDockTop),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            CashewSpacing.s4,
            16,
            CashewSpacing.s4,
            bottomInset > 0 ? bottomInset + 8 : 14,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: `服务器设置` (18px Medium) + `Btn_Close` (32x32, r=10)
              Row(
                children: [
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '服务器设置',
                      style: CashewTypography.cjk(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        color: colors.ink,
                      ),
                    ),
                  ),
                  CashewHeaderIconButton.close(
                    key: const Key('server_settings_close_btn'),
                    iconColor: isDark
                        ? const Color(0xFFE2E8F0)
                        : const Color(0xFF334155),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // `ServerInputCard` (20:4619): r=18, fill #FFFFFF / Dark #1A2230, pad 16
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceCard,
                  borderRadius: BorderRadius.circular(CashewRadius.dayCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '服务器地址',
                            style: CashewTypography.cjk(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: colors.ink,
                            ),
                          ),
                        ),
                        Container(
                          key: const Key('server_settings_status_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            widget.syncStatusLabel,
                            style: CashewTypography.cjk(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Read-only URL display box (20:4624): minH 48, r=12, NO ClearIcon
                    Container(
                      key: const Key('server_settings_readonly_url'),
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? colors.surfaceSubtle
                            : const Color(0xFFF4F7FC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? colors.borderHairline
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.serverUrl,
                              style: CashewTypography.cjk(
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                color: colors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 16,
                            color: colors.ink3,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '登录状态下仅可只读查看；如需切换服务器，请先在「我的」底部退出登录。',
                      key: const Key('server_settings_switch_hint'),
                      style: CashewTypography.caption(color: colors.ink3),
                    ),
                    if (_testResult != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('server_settings_test_result'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _testResult!.ok
                              ? colors.incomeSoftBg
                              : colors.expenseSoftBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _testResult!.message,
                          style: CashewTypography.captionMedium(
                            color: _testResult!.ok
                                ? colors.income
                                : colors.expense,
                          ),
                        ),
                      ),
                      if (_testResult?.issue ==
                              ServerCompatibilityIssue.appUpgrade &&
                          widget.onCheckForUpdate != null)
                        TextButton(
                          onPressed: widget.onCheckForUpdate,
                          child: const Text('检查更新'),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // `ActionRow` (20:4629): `Btn_测试连接` (h=46, r=14, 1.2px #0066F0 border)
              // Logged-in read-only mode intentionally omits `Btn_保存` per docs/design.md §2 & §15.
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  key: const Key('server_settings_test_btn'),
                  onPressed: _isTesting ? null : _handleTestConnection,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.surfaceCard,
                    foregroundColor: colors.brandText,
                    side: BorderSide(color: colors.brandText, width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(CashewRadius.field),
                    ),
                  ),
                  child: _isTesting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.brandText,
                          ),
                        )
                      : Text(
                          '测试连接',
                          style: CashewTypography.cjk(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: colors.brandText,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 20),

              // HomeIndicator (20:4634): 134 x 5, r=3
              Center(
                child: Container(
                  width: 134,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.ink.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
