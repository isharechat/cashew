import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/app_update_service.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';

/// Figma 12C · 版本与更新 (`50:19820`).
class AppUpdateSheet extends StatefulWidget {
  const AppUpdateSheet({
    super.key,
    required this.installedLabel,
    required this.check,
    this.checkImmediately = false,
  });

  final String installedLabel;
  final Future<AppUpdateResult> Function() check;
  final bool checkImmediately;

  static Future<void> show(
    BuildContext context,
    CashewAppController controller, {
    bool checkImmediately = false,
  }) async {
    final updates = controller.appUpdates;
    await showCashewBottomSheet<void>(
      context: context,
      builder: (_) => AppUpdateSheet(
        installedLabel:
            updates?.installed.label ?? controller.apiClient.clientVersion,
        check:
            updates?.check ??
            () async => const AppUpdateResult(AppUpdateStatus.unconfigured),
        checkImmediately: checkImmediately,
      ),
    );
  }

  @override
  State<AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends State<AppUpdateSheet> {
  AppUpdateResult? _result;
  bool _checking = false;
  bool _opening = false;
  bool _openFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.checkImmediately) _check();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = null;
      _openFailed = false;
    });
    final result = await widget.check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = result;
    });
  }

  Future<void> _openRelease(Uri uri) async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _openFailed = false;
    });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      // Leave the release available so the user can retry opening the link.
    }
    if (!mounted) return;
    setState(() {
      _opening = false;
      _openFailed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final release = _result?.releasePage;
    final (message, messageColor) = switch (_result?.status) {
      AppUpdateStatus.available => (
        '发现新版本 ${_result!.latest!.version}（构建 ${_result!.latest!.buildNumber}）',
        colors.brandText,
      ),
      AppUpdateStatus.current => ('已是最新版本', colors.ink3),
      AppUpdateStatus.noRelease => ('当前渠道暂无可用发布', colors.ink3),
      AppUpdateStatus.unconfigured => ('当前渠道未配置更新', colors.ink3),
      AppUpdateStatus.failed => ('检查更新失败，请重试', colors.expense),
      null => (null, colors.ink3),
    };

    return CashewBottomSheetShell(
      title: '版本与更新',
      titleStyle: CashewTypography.sectionTitle(color: colors.ink),
      headerPadding: const EdgeInsets.symmetric(vertical: 1),
      onClose: () => Navigator.of(context).pop(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              constraints: BoxConstraints(minHeight: message == null ? 54 : 80),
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
                          '当前版本',
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.installedLabel,
                          textAlign: TextAlign.end,
                          style: CashewTypography.numeric(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: colors.ink3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 9),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: CashewTypography.cjk(
                          fontSize: 13,
                          color: messageColor,
                        ),
                      ),
                    ),
                  ],
                  if (_openFailed) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '暂时无法打开发布页，请重试',
                        style: CashewTypography.caption(color: colors.expense),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            CashewPrimaryButton(
              label: switch ((_checking, release, _result?.status)) {
                (true, _, _) => '正在检查…',
                (_, final Uri _, _) => '前往发布页',
                (_, _, AppUpdateStatus.failed) => '重试',
                _ => '检查更新',
              },
              onPressed: release == null ? _check : () => _openRelease(release),
              isLoading: _checking || _opening,
              borderRadius: CashewRadius.field,
              minHeight: 46,
              fullWidth: true,
            ),
          ],
        ),
      ),
    );
  }
}
