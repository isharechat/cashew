import 'package:material_ui/material_ui.dart';

import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../profile/app_update_sheet.dart';
import 'cashew_app_controller.dart';

enum _AuthFormMode { login, register }

/// 1:1 Figma restoration of `00 登录` (`31:6157`), `00A 登录 · 服务器设置弹窗`
/// (`31:6406`), `00B 注册` (`31:6466`), and `00 登录 · 深色` (`31:6723`).
///
/// Main screen hierarchy:
/// - Brand Logo (`assets/profile/cashew.png` in electric-blue gradient badge)
/// - Frosted glass form card: Account (`账号`), Password (`密码`), primary Login
///   button (`登录`), with optional Register mode (`去注册` / `返回登录`)
/// - Pinned bottom entry: `服务器设置` (opens the pre-login server setup drawer)
class ServerSetupAuthScreen extends StatefulWidget {
  const ServerSetupAuthScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<ServerSetupAuthScreen> createState() => _ServerSetupAuthScreenState();
}

class _ServerSetupAuthScreenState extends State<ServerSetupAuthScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _nicknameController = TextEditingController();
  final TextEditingController _inviteCodeController = TextEditingController();

  _AuthFormMode _mode = _AuthFormMode.login;
  bool _obscurePassword = true;
  String? _localError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _openServerSettingsSheet() async {
    FocusScope.of(context).unfocus();
    setState(() => _localError = null);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) =>
          _PreLoginServerSettingsSheet(controller: widget.controller),
    );
  }

  Future<void> _handleSubmitAuth() async {
    FocusScope.of(context).unfocus();
    setState(() => _localError = null);

    final ctrl = widget.controller;
    if (ctrl.verifiedMeta == null) {
      final savedUrl = ctrl.lastServerUrl.trim();
      if (savedUrl.isEmpty) {
        setState(() => _localError = '请先点击下方「服务器设置」配置服务器地址');
        return;
      }
      final ok = await ctrl.testServerConnection(savedUrl);
      if (!ok || !mounted) {
        if (mounted) {
          setState(
            () => _localError = ctrl.connectionError ?? '服务器连接失败，请检查服务器设置',
          );
        }
        return;
      }
    }

    if (_mode == _AuthFormMode.login) {
      await ctrl.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
    } else {
      await ctrl.register(
        email: _emailController.text,
        password: _passwordController.text,
        nickname: _nicknameController.text,
        inviteCode: _inviteCodeController.text,
      );
    }
  }

  String _serverHostLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '未配置';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.host.isNotEmpty) {
      return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    final isRegister = _mode == _AuthFormMode.register;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final meta = ctrl.verifiedMeta;
              final isVerified = meta != null;
              final busy = ctrl.isSubmittingAuth || ctrl.isTestingConnection;
              final displayedError = _localError ?? ctrl.authError;
              final activeUrl = ctrl.verifiedServerUrl ?? ctrl.lastServerUrl;
              final hasServerUrl = activeUrl.trim().isNotEmpty;
              final serverDotColor = isVerified
                  ? colors.income
                  : (ctrl.connectionError != null
                        ? colors.expense
                        : colors.pending);
              final logoSize = isRegister ? 62.0 : 76.0;

              return CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: isRegister ? 24 : 52),

                          // Brand Logo + App Title
                          Center(
                            child: AnimatedContainer(
                              key: const Key('login_brand_logo'),
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOut,
                              width: logoSize,
                              height: logoSize,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(
                                  isRegister ? 18 : 22,
                                ),
                                border: Border.all(
                                  color: colors.borderHairline,
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.shadowAmbient,
                                    offset: const Offset(0, 8),
                                    blurRadius: 20,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Image.asset(
                                  'assets/profile/cashew.png',
                                  width: logoSize * 0.78,
                                  height: logoSize * 0.78,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '金小满',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.cjk(
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                              color: colors.ink,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '个人与家庭记账',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.cjk(
                              fontSize: 13,
                              color: colors.ink3,
                              height: 1.4,
                            ),
                          ),
                          SizedBox(height: isRegister ? 20 : 28),

                          // Main Login / Register Glass Card
                          CashewGlassCard(
                            borderRadius: 22,
                            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CashewInputField(
                                  key: const Key('auth_email_input'),
                                  label: '账号',
                                  controller: _emailController,
                                  hintText: '请输入邮箱账号',
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  enabled: !busy,
                                  prefixIcon: Icons.mail_outline_rounded,
                                ),
                                const SizedBox(height: 14),
                                CashewInputField(
                                  key: const Key('auth_password_input'),
                                  label: '密码',
                                  controller: _passwordController,
                                  hintText: isRegister ? '至少 8 位字符' : '请输入密码',
                                  obscureText: _obscurePassword,
                                  textInputAction: isRegister
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  enabled: !busy,
                                  prefixIcon: Icons.lock_outline_rounded,
                                  suffix: IconButton(
                                    key: const Key(
                                      'auth_password_visibility_btn',
                                    ),
                                    tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                                    onPressed: () {
                                      setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      );
                                    },
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 22,
                                      color: colors.ink3,
                                    ),
                                  ),
                                  onSubmitted: isRegister
                                      ? null
                                      : (_) => _handleSubmitAuth(),
                                ),
                                if (isRegister) ...[
                                  const SizedBox(height: 14),
                                  CashewInputField(
                                    key: const Key('auth_nickname_input'),
                                    label: '昵称',
                                    controller: _nicknameController,
                                    hintText: '例如 金小满',
                                    textInputAction: TextInputAction.next,
                                    enabled: !busy,
                                    prefixIcon: Icons.person_outline_rounded,
                                  ),
                                  const SizedBox(height: 14),
                                  CashewInputField(
                                    key: const Key('auth_invite_input'),
                                    label: (meta?.openRegistration ?? false)
                                        ? '邀请码（选填）'
                                        : '邀请码（必填）',
                                    controller: _inviteCodeController,
                                    hintText: '输入管理员提供的邀请码',
                                    textInputAction: TextInputAction.done,
                                    enabled: !busy,
                                    prefixIcon:
                                        Icons.confirmation_number_outlined,
                                    onSubmitted: (_) => _handleSubmitAuth(),
                                  ),
                                ],
                                if (displayedError != null) ...[
                                  const SizedBox(height: 14),
                                  _StatusBanner(
                                    key: const Key('auth_error_banner'),
                                    icon: Icons.error_outline_rounded,
                                    text: displayedError,
                                    foreground: colors.expense,
                                    background: colors.expenseSoftBg,
                                  ),
                                  if (ctrl.connectionCompatibilityIssue ==
                                      ServerCompatibilityIssue.appUpgrade)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton(
                                        onPressed: () => AppUpdateSheet.show(
                                          context,
                                          ctrl,
                                          checkImmediately: true,
                                        ),
                                        child: const Text('检查更新'),
                                      ),
                                    ),
                                ],
                                const SizedBox(height: 20),
                                CashewPrimaryButton(
                                  key: const Key('auth_submit_button'),
                                  label: isRegister ? '注册并进入' : '登录',
                                  fullWidth: true,
                                  borderRadius: CashewRadius.field,
                                  minHeight: 48,
                                  isLoading: busy,
                                  onPressed: _handleSubmitAuth,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Lightweight Login / Register mode toggle
                          Center(
                            child: InkWell(
                              key: const Key('auth_toggle_mode_button'),
                              borderRadius: BorderRadius.circular(10),
                              onTap: busy
                                  ? null
                                  : () {
                                      setState(() {
                                        _localError = null;
                                        _mode = isRegister
                                            ? _AuthFormMode.login
                                            : _AuthFormMode.register;
                                      });
                                    },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 4,
                                  children: [
                                    Text(
                                      isRegister ? '已有账号？' : '还没有账号？',
                                      style: CashewTypography.cjk(
                                        fontSize: 13,
                                        color: colors.ink3,
                                      ),
                                    ),
                                    Text(
                                      isRegister ? '返回登录' : '去注册',
                                      style: CashewTypography.cjk(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: colors.brandText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          const Spacer(),
                          const SizedBox(height: 16),

                          // Bottom Server Settings Bar
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Material(
                              color: colors.glassCardFill,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: colors.borderHairline),
                              ),
                              elevation: 0,
                              child: InkWell(
                                key: const Key('login_server_settings_button'),
                                borderRadius: BorderRadius.circular(16),
                                onTap: _openServerSettingsSheet,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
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
                                      Icon(
                                        Icons.dns_outlined,
                                        size: 22,
                                        color: colors.brandText,
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '服务器设置',
                                        style: CashewTypography.billTitle(
                                          color: colors.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                color: serverDotColor,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                hasServerUrl
                                                    ? _serverHostLabel(
                                                        activeUrl,
                                                      )
                                                    : '未配置',
                                                key: const Key(
                                                  'login_server_status_text',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: CashewTypography.numeric(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w400,
                                                  color: colors.ink2,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 18,
                                              color: colors.ink3,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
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

/// Pre-login Server Settings bottom drawer matching Figma `00A 登录 · 服务器设置弹窗`
/// (`31:6406`) & `27 服务器设置 · 底部弹窗` (`20:4612`).
class _PreLoginServerSettingsSheet extends StatefulWidget {
  const _PreLoginServerSettingsSheet({required this.controller});

  final CashewAppController controller;

  @override
  State<_PreLoginServerSettingsSheet> createState() =>
      _PreLoginServerSettingsSheetState();
}

class _PreLoginServerSettingsSheetState
    extends State<_PreLoginServerSettingsSheet> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text:
          widget.controller.verifiedServerUrl ??
          widget.controller.lastServerUrl,
    );
    _urlController.addListener(_onUrlChanged);
  }

  void _onUrlChanged() {
    final verified = widget.controller.verifiedServerUrl;
    if (verified != null && _urlController.text.trim() != verified) {
      widget.controller.clearConnectionVerification();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _urlController.removeListener(_onUrlChanged);
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _handleTest() async {
    FocusScope.of(context).unfocus();
    await widget.controller.testServerConnection(_urlController.text);
  }

  Future<void> _handleSave() async {
    FocusScope.of(context).unfocus();
    final ctrl = widget.controller;
    final trimmed = _urlController.text.trim();
    if (ctrl.verifiedMeta != null &&
        ctrl.verifiedServerUrl != null &&
        ctrl.verifiedServerUrl == trimmed) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final ok = await ctrl.testServerConnection(trimmed);
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  String _shortId(String id) => id.length > 8 ? id.substring(0, 8) : id;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final ctrl = widget.controller;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: Container(
        key: const Key('prelogin_server_settings_sheet'),
        decoration: BoxDecoration(
          color: colors.drawerFill,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(CashewRadius.keypadDockTop),
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final meta = ctrl.verifiedMeta;
              final isVerified = meta != null;
              final hasError = ctrl.connectionError != null;
              final (badgeLabel, badgeBg, badgeFg) = isVerified
                  ? ('已连接', colors.incomeSoftBg, colors.income)
                  : (hasError
                        ? ('连接失败', colors.expenseSoftBg, colors.expense)
                        : ('未验证', colors.surfaceMuted, colors.ink3));

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  CashewSpacing.s4,
                  16,
                  CashewSpacing.s4,
                  bottomPad > 0 ? bottomPad + 10 : 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header: 服务器设置 + Close button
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
                          iconColor: colors.ink2,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ServerInputCard (matching Figma 20:4619 / 31:6406)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceCard,
                        borderRadius: BorderRadius.circular(18),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badgeLabel,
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
                          TextField(
                            key: const Key('server_url_input'),
                            controller: _urlController,
                            keyboardType: TextInputType.url,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _handleTest(),
                            style: CashewTypography.numeric(
                              fontSize: 15,
                              fontWeight: FontWeight.w400,
                              color: colors.ink,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: isDark
                                  ? colors.inputFill
                                  : colors.canvas,
                              hintText: 'https://sync.example.com',
                              hintStyle: CashewTypography.body(
                                color: colors.ink3,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              suffixIcon: _urlController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      key: const Key('server_url_clear_btn'),
                                      tooltip: '清空',
                                      onPressed: () => _urlController.clear(),
                                      icon: Icon(
                                        Icons.cancel_rounded,
                                        size: 22,
                                        color: colors.ink3,
                                      ),
                                    ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: colors.borderSubtle,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: colors.brandText,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                          if (hasError) ...[
                            const SizedBox(height: 10),
                            _StatusBanner(
                              key: const Key('connection_error_banner'),
                              icon: Icons.error_outline_rounded,
                              text: ctrl.connectionError!,
                              foreground: colors.expense,
                              background: colors.expenseSoftBg,
                            ),
                            if (ctrl.connectionCompatibilityIssue ==
                                ServerCompatibilityIssue.appUpgrade)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => AppUpdateSheet.show(
                                    context,
                                    ctrl,
                                    checkImmediately: true,
                                  ),
                                  child: const Text('检查更新'),
                                ),
                              ),
                          ] else if (isVerified) ...[
                            const SizedBox(height: 10),
                            _StatusBanner(
                              key: const Key('connection_success_banner'),
                              icon: Icons.check_circle_outline_rounded,
                              text:
                                  '连接成功 · 协议 v${meta.protocolVersion} · 实例 ${_shortId(meta.instanceId)}',
                              foreground: colors.income,
                              background: colors.incomeSoftBg,
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            '登录后不可修改服务器地址，不同实例数据相互隔离。',
                            style: CashewTypography.caption(color: colors.ink3),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ActionRow: 测试连接 (outlined) + 保存 (electric blue primary)
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton(
                              key: const Key('test_connection_button'),
                              onPressed: ctrl.isTestingConnection
                                  ? null
                                  : _handleTest,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: colors.surfaceCard,
                                foregroundColor: colors.brandText,
                                side: BorderSide(
                                  color: colors.brandText,
                                  width: 1.2,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    CashewRadius.field,
                                  ),
                                ),
                              ),
                              child: ctrl.isTestingConnection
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
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: CashewPrimaryButton(
                            key: const Key('save_server_button'),
                            label: '保存',
                            fullWidth: true,
                            borderRadius: CashewRadius.field,
                            minHeight: 46,
                            isLoading: ctrl.isTestingConnection,
                            onPressed: _handleSave,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    super.key,
    required this.icon,
    required this.text,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final String text;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(CashewRadius.tokenRow),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: CashewTypography.captionMedium(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
