import 'package:material_ui/material_ui.dart';

import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';

/// Streamlined Account & Security screen focused strictly on password security.
///
/// Admin registration invites and logout/server switching live directly under
/// `我的` (`ProfileScreen`) for clearer information hierarchy.
class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _isChangingPassword = false;
  String? _passwordFeedback;
  bool _passwordSuccess = false;

  @override
  void dispose() {
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleChangePassword() async {
    final cur = _currentPasswordCtrl.text;
    final next = _newPasswordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;
    if (cur.isEmpty || next.length < 8) {
      setState(() {
        _passwordSuccess = false;
        _passwordFeedback = '请输入当前密码，且新密码长度不少于 8 位';
      });
      return;
    }
    if (next != confirm) {
      setState(() {
        _passwordSuccess = false;
        _passwordFeedback = '两次输入的新密码不一致';
      });
      return;
    }

    setState(() {
      _isChangingPassword = true;
      _passwordFeedback = null;
    });

    try {
      await widget.controller.changePassword(
        currentPassword: cur,
        newPassword: next,
      );
      if (!mounted) return;
      setState(() {
        _passwordSuccess = true;
        _passwordFeedback = '密码已更新，全部设备会话已撤销，请重新登录。';
      });
      _currentPasswordCtrl.clear();
      _newPasswordCtrl.clear();
      _confirmPasswordCtrl.clear();
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _passwordSuccess = false;
        _passwordFeedback = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _passwordSuccess = false;
        _passwordFeedback = '修改密码失败：$e';
      });
    } finally {
      if (mounted) setState(() => _isChangingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: CashewBackTitleRow(
                  backKey: const Key('security_back_btn'),
                  title: '账号与安全',
                  titleStyle: CashewTypography.pageTitle(color: colors.ink),
                  onBack: () => Navigator.of(context).maybePop(),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    CashewGlassCard(
                      borderColor: isDark ? colors.borderHairline : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '修改密码',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '修改密码后将立即撤销所有已登录设备的刷新令牌。',
                            style: CashewTypography.caption(color: colors.ink3),
                          ),
                          const SizedBox(height: 14),
                          CashewInputField(
                            key: const Key('security_current_password'),
                            label: '当前密码',
                            controller: _currentPasswordCtrl,
                            hintText: '请输入当前密码',
                            obscureText: true,
                          ),
                          const SizedBox(height: 10),
                          CashewInputField(
                            key: const Key('security_new_password'),
                            label: '新密码',
                            controller: _newPasswordCtrl,
                            hintText: '至少 8 位字符',
                            obscureText: true,
                          ),
                          const SizedBox(height: 10),
                          CashewInputField(
                            key: const Key('security_confirm_password'),
                            label: '确认新密码',
                            controller: _confirmPasswordCtrl,
                            hintText: '再次输入新密码',
                            obscureText: true,
                          ),
                          if (_passwordFeedback != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _passwordFeedback!,
                              key: const Key('security_password_feedback'),
                              style: CashewTypography.captionMedium(
                                color: _passwordSuccess
                                    ? colors.income
                                    : colors.expense,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          CashewPrimaryButton(
                            key: const Key('security_change_password_btn'),
                            label: '更新密码',
                            fullWidth: true,
                            borderRadius: 14,
                            minHeight: 48,
                            isLoading: _isChangingPassword,
                            onPressed: _handleChangePassword,
                          ),
                          if (_passwordSuccess) ...[
                            const SizedBox(height: 10),
                            CashewSecondaryButton(
                              key: const Key('security_relogin_btn'),
                              label: '前往重新登录',
                              fullWidth: true,
                              borderRadius: 14,
                              minHeight: 46,
                              onPressed: () {
                                widget.controller.requireReauthentication(
                                  message: '密码已更新，请使用新密码重新登录',
                                );
                                Navigator.of(context).popUntil(
                                  (route) => route.isFirst,
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
