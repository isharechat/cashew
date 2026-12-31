import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';

/// Dedicated admin page for generating, listing, copying, and revoking
/// registration invite codes (moved out of `账号与安全` into `我的 → 管理员`).
class RegistrationInvitesScreen extends StatefulWidget {
  const RegistrationInvitesScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<RegistrationInvitesScreen> createState() =>
      _RegistrationInvitesScreenState();
}

class _RegistrationInvitesScreenState extends State<RegistrationInvitesScreen> {
  final _inviteNoteCtrl = TextEditingController();

  bool _isLoadingInvites = false;
  bool _isCreatingInvite = false;
  final Set<String> _revokingIds = <String>{};
  String? _inviteError;
  List<RegistrationInviteDto> _invites = const [];

  @override
  void initState() {
    super.initState();
    _loadInvites();
  }

  @override
  void dispose() {
    _inviteNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInvites() async {
    setState(() {
      _isLoadingInvites = true;
      _inviteError = null;
    });
    try {
      final list = await widget.controller.listRegistrationInvites();
      if (!mounted) return;
      setState(() => _invites = list);
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = '加载邀请码失败：$e');
    } finally {
      if (mounted) setState(() => _isLoadingInvites = false);
    }
  }

  Future<void> _handleCreateInvite() async {
    setState(() {
      _isCreatingInvite = true;
      _inviteError = null;
    });
    try {
      final created = await widget.controller.createRegistrationInvite(
        note: _inviteNoteCtrl.text.trim(),
      );
      _inviteNoteCtrl.clear();
      if (!mounted) return;
      setState(() => _invites = [created, ..._invites]);
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = '生成邀请码失败：$e');
    } finally {
      if (mounted) setState(() => _isCreatingInvite = false);
    }
  }

  Future<void> _handleRevokeInvite(String inviteId) async {
    if (_revokingIds.contains(inviteId)) return;
    setState(() {
      _revokingIds.add(inviteId);
      _inviteError = null;
    });
    try {
      final revoked = await widget.controller.revokeRegistrationInvite(
        inviteId,
      );
      if (!mounted) return;
      setState(() {
        _invites = _invites
            .map((i) => i.id == inviteId ? revoked : i)
            .toList(growable: false);
      });
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() => _inviteError = e.message);
    } finally {
      if (mounted) {
        setState(() => _revokingIds.remove(inviteId));
      }
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已复制邀请码')));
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
                  backKey: const Key('invites_back_btn'),
                  title: '注册邀请码',
                  titleStyle: CashewTypography.pageTitle(color: colors.ink),
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: CashewHeaderIconButton(
                    key: const Key('invites_refresh_btn'),
                    icon: Icons.refresh_rounded,
                    iconSize: 22,
                    tooltip: '刷新邀请码',
                    onTap: _isLoadingInvites ? null : _loadInvites,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    CashewGlassCard(
                      key: const Key('registration_invites_create_card'),
                      borderColor: isDark ? colors.borderHairline : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '生成新邀请码',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '新用户注册自部署实例时使用，可随时撤销失效。',
                            style: CashewTypography.caption(color: colors.ink3),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: CashewInputField(
                                  key: const Key('invite_note_input'),
                                  label: '邀请码备注（可选）',
                                  controller: _inviteNoteCtrl,
                                  hintText: '如家人使用',
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                height: 46,
                                child: CashewPrimaryButton(
                                  key: const Key('invite_create_btn'),
                                  label: '生成',
                                  isLoading: _isCreatingInvite,
                                  onPressed: _handleCreateInvite,
                                ),
                              ),
                            ],
                          ),
                          if (_inviteError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _inviteError!,
                              key: const Key('invite_error_text'),
                              style: CashewTypography.captionMedium(
                                color: colors.expense,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: CashewSpacing.cardGap),
                    CashewGlassCard(
                      key: const Key('registration_invites_list_card'),
                      borderColor: isDark ? colors.borderHairline : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '邀请码列表（${_invites.length}）',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_isLoadingInvites)
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (_invites.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                '暂无注册邀请码',
                                textAlign: TextAlign.center,
                                style: CashewTypography.caption(
                                  color: colors.ink3,
                                ),
                              ),
                            )
                          else
                            for (final inv in _invites)
                              Container(
                                key: Key('invite_row_${inv.id}'),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: colors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(12),
                                  border: isDark
                                      ? Border.all(
                                          color: colors.borderHairline,
                                          width: 1,
                                        )
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            inv.code,
                                            style: CashewTypography.numeric(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: inv.isRevoked
                                                  ? colors.ink3
                                                  : colors.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${inv.note?.isNotEmpty == true ? '${inv.note} · ' : ''}已使用 ${inv.usedCount} 次${inv.isRevoked ? ' · 已撤销' : ''}',
                                            style: CashewTypography.caption(
                                              color: colors.ink3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!inv.isRevoked) ...[
                                      IconButton(
                                        tooltip: '复制邀请码',
                                        onPressed: () => _copyCode(inv.code),
                                        icon: Icon(
                                          Icons.copy_rounded,
                                          size: 20,
                                          color: colors.brandText,
                                        ),
                                      ),
                                      TextButton(
                                        key: Key('invite_revoke_${inv.id}'),
                                        onPressed:
                                            _revokingIds.contains(inv.id)
                                            ? null
                                            : () =>
                                                  _handleRevokeInvite(inv.id),
                                        child: Text(
                                          _revokingIds.contains(inv.id)
                                              ? '撤销中...'
                                              : '撤销',
                                          style: CashewTypography.captionMedium(
                                            color: colors.expense,
                                          ),
                                        ),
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
            ],
          ),
        ),
      ),
    );
  }
}
