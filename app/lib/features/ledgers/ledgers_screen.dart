import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import 'ledger_detail_screen.dart';
import 'ledger_edit_screen.dart';
import 'ledger_cover_art.dart';

/// Screen `23 多账本` (`20:4353`) + auxiliary 已隐藏账本管理 / 邀请码加入 /
/// 0 账本空态, per `docs/design.md` §3.2 & §7.4.
class CashewLedgersScreen extends StatefulWidget {
  const CashewLedgersScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<CashewLedgersScreen> createState() => _CashewLedgersScreenState();
}

class _CashewLedgersScreenState extends State<CashewLedgersScreen> {
  String _query = '';

  Future<void> _openCreateScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LedgerFormScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _openDetail(String ledgerId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LedgerDetailScreen(
          controller: widget.controller,
          ledgerId: ledgerId,
        ),
      ),
    );
  }

  Future<void> _openJoinSheet() async {
    final ctrl = widget.controller;
    await showCashewBottomSheet<void>(
      context: context,
      builder: (sheetContext) => _JoinLedgerSheet(controller: ctrl),
    );
  }

  Future<void> _openHiddenLedgersSheet() async {
    final ctrl = widget.controller;
    final action = await showCashewBottomSheet<({String type, String? ledgerId})>(
      context: context,
      builder: (sheetContext) => _HiddenLedgersSheet(controller: ctrl),
    );
    if (!mounted || action == null) return;
    if (action.type == 'join') {
      await _openJoinSheet();
    } else if (action.type == 'detail' && action.ledgerId != null) {
      await _openDetail(action.ledgerId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final visible = ctrl.visibleLedgers;
              final query = _query.trim();
              final filtered = query.isEmpty
                  ? visible
                  : visible.where((l) => l.name.contains(query)).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: CashewBackTitleRow(
                      backKey: const Key('ledgers_back_button'),
                      title: '多账本',
                      onBack: () => Navigator.of(context).maybePop(),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SquareIconButton(
                            key: const Key('ledgers_add_button'),
                            tooltip: '新建账本',
                            filled: true,
                            icon: Icons.add_rounded,
                            onTap: _openCreateScreen,
                          ),
                          const SizedBox(width: 10),
                          _SquareIconButton(
                            key: const Key('ledgers_settings_button'),
                            tooltip: '已隐藏账本',
                            filled: false,
                            icon: Icons.settings_outlined,
                            onTap: _openHiddenLedgersSheet,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _LedgerSearchBar(
                      query: _query,
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: CashewPullToRefresh(
                      controller: ctrl,
                      child: filtered.isEmpty
                          ? _buildEmptyState(ctrl, hasQuery: query.isNotEmpty)
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final ledger = filtered[index];
                                return _LedgerCoverCard(
                                  ledgerName: ledger.name,
                                  coverKey: ledger.coverKey,
                                  isActive: ledger.id == ctrl.selectedLedgerId,
                                  onTap: () async {
                                    await ctrl.selectLedger(ledger.id);
                                    if (context.mounted) {
                                      Navigator.of(context).maybePop();
                                    }
                                  },
                                  onOpenDetail: () => _openDetail(ledger.id),
                                );
                              },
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

  Widget _buildEmptyState(CashewAppController ctrl, {required bool hasQuery}) {
    final colors = context.cashewColors;
    if (hasQuery) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 120),
          child: Center(
            child: Text(
              '未找到匹配的账本',
              style: CashewTypography.body(color: colors.ink3),
            ),
          ),
        ),
      );
    }
    final zeroLedger = ctrl.ledgers.isEmpty;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      child: Column(
        children: [
          Icon(Icons.bookmarks_outlined, size: 44, color: colors.ink3),
          const SizedBox(height: 12),
          Text(
            zeroLedger ? '还没有任何账本' : '没有匹配的账本',
            style: CashewTypography.sectionTitle(color: colors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            zeroLedger ? '新建一个账本开始记账，或通过邀请码加入他人共享的账本' : '试试其它关键词',
            textAlign: TextAlign.center,
            style: CashewTypography.caption(color: colors.ink3),
          ),
          const SizedBox(height: 20),
          if (zeroLedger) ...[
            CashewPrimaryButton(
              key: const Key('ledgers_empty_create_button'),
              label: '新建账本',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 48,
              onPressed: _openCreateScreen,
            ),
            const SizedBox(height: 10),
            CashewSecondaryButton(
              key: const Key('ledgers_empty_join_button'),
              label: '通过邀请码加入账本',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 48,
              onPressed: _openJoinSheet,
            ),
          ] else ...[
            CashewSecondaryButton(
              label: '清空搜索',
              onPressed: () => setState(() => _query = ''),
            ),
          ],
        ],
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.filled,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewHeaderIconButton(
      icon: icon,
      iconSize: 23,
      size: 42,
      shape: CashewHeaderIconShape.rounded,
      borderRadius: 13,
      backgroundColor: filled ? colors.ink : colors.surfaceCard,
      iconColor: filled ? colors.surfaceCard : colors.ink,
      elevated: !filled,
      tooltip: tooltip,
      onTap: onTap,
    );
  }
}

/// `LedgerSearchBar` (`20:4377`): `358×42, r=12`, white fill, search glyph.
class _LedgerSearchBar extends StatefulWidget {
  const _LedgerSearchBar({required this.query, required this.onChanged});

  final String query;
  final ValueChanged<String> onChanged;

  @override
  State<_LedgerSearchBar> createState() => _LedgerSearchBarState();
}

class _LedgerSearchBarState extends State<_LedgerSearchBar> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.query,
  );

  @override
  void didUpdateWidget(covariant _LedgerSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 21, color: colors.ink3),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('ledgers_search_field'),
              controller: _controller,
              onChanged: widget.onChanged,
              style: CashewTypography.body(color: colors.ink)
                  .copyWith(fontSize: 14),
              cursorColor: colors.brandText,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '搜索账本名称',
                hintStyle: CashewTypography.caption(
                  color: colors.inputPlaceholderOnWhite,
                ).copyWith(fontSize: 14),
              ),
            ),
          ),
          if (widget.query.isNotEmpty)
            InkWell(
              key: const Key('ledgers_search_clear'),
              onTap: () {
                _controller.clear();
                widget.onChanged('');
              },
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.close_rounded, size: 21, color: colors.ink3),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ledger cover card (`358×136, r=18, clip`): centered white title with
/// shadow, top-right `⋮` → detail, bottom-right `ActiveCheck` on the active
/// ledger. Tap switches the active ledger and pops back to Bill Home.
class _LedgerCoverCard extends StatelessWidget {
  const _LedgerCoverCard({
    required this.ledgerName,
    required this.coverKey,
    required this.isActive,
    required this.onTap,
    required this.onOpenDetail,
    this.compact = false,
  });

  final String ledgerName;
  final String coverKey;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onOpenDetail;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact ? 84 : 136,
      child: CashewCoverArt(
        coverKey: coverKey,
        height: compact ? 84 : 136,
        child: Stack(
          children: [
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 56),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          // Scrim guarantees >= 4.9:1 WCAG AA contrast even on
                          // pure white, and >= 7.1:1 on sunset dunes.
                          color: const Color(0x9E0F172A),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          ledgerName,
                          key: const Key('ledger_cover_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: CashewTypography.cjk(
                            fontSize: compact ? 16 : 20,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: InkWell(
                key: const Key('ledger_more_button'),
                onTap: onOpenDetail,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.more_vert_rounded,
                    size: 22,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            if (isActive)
              Positioned(
                right: 14,
                bottom: 12,
                child: Container(
                  key: const Key('ledger_active_check'),
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: Color(0xFF0066F0),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 已隐藏账本管理抽屉：列出隐藏账本，一键恢复显示（个人视图级 `hidden_at`）。
class _HiddenLedgersSheet extends StatelessWidget {
  const _HiddenLedgersSheet({required this.controller});

  final CashewAppController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '已隐藏账本',
      onClose: () => Navigator.of(context).pop(),
      trailing: TextButton.icon(
        key: const Key('hidden_ledgers_join_button'),
        onPressed: () {
          Navigator.of(context).pop((type: 'join', ledgerId: null));
        },
        icon: const Icon(Icons.add_rounded, size: 21),
        label: const Text('加入账本'),
        style: TextButton.styleFrom(
          foregroundColor: colors.brandText,
          textStyle: CashewTypography.labelMedium(color: colors.brandText),
        ),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final hidden = controller.hiddenLedgers;
          if (hidden.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                '没有已隐藏的账本',
                textAlign: TextAlign.center,
                style: CashewTypography.body(color: colors.ink3),
              ),
            );
          }
          return ListView.separated(
            shrinkWrap: true,
            itemCount: hidden.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final ledger = hidden[index];
              return Row(
                children: [
                  Expanded(
                    child: _LedgerCoverCard(
                      ledgerName: ledger.name,
                      coverKey: ledger.coverKey,
                      isActive: ledger.id == controller.selectedLedgerId,
                      compact: true,
                      onTap: () async {
                        await controller.setLedgerHidden(
                          ledgerId: ledger.id,
                          hidden: false,
                        );
                      },
                      onOpenDetail: () async {
                        await controller.setLedgerHidden(
                          ledgerId: ledger.id,
                          hidden: false,
                        );
                        if (context.mounted) {
                          Navigator.of(
                            context,
                          ).pop((type: 'detail', ledgerId: ledger.id));
                        }
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// 邀请码加入账本弹窗（复用 `3:7` 底部抽屉模板；`docs/design.md` §7.4）。
class _JoinLedgerSheet extends StatefulWidget {
  const _JoinLedgerSheet({required this.controller});

  final CashewAppController controller;

  @override
  State<_JoinLedgerSheet> createState() => _JoinLedgerSheetState();
}

class _JoinLedgerSheetState extends State<_JoinLedgerSheet> {
  final TextEditingController _codeController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入邀请码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final response = await widget.controller.joinLedgerByInvite(
        inviteCode: code,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已加入「${response.ledger.name}」')));
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _joinErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '加入失败，请稍后重试';
      });
    }
  }

  static String _joinErrorMessage(CashewApiException e) {
    switch (e.errorResponse?.errorCode) {
      case CashewErrorCode.ledgerInviteInvalid:
        return '邀请码无效或已过期';
      case CashewErrorCode.resourceNotFound:
        return '邀请码无效或已过期';
      default:
        return '加入失败，请稍后重试';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '加入账本',
      onClose: () => Navigator.of(context).pop(),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '账本邀请码',
              style: CashewTypography.labelMedium(color: colors.ink2),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.borderSubtle),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                key: const Key('join_invite_code_field'),
                controller: _codeController,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '输入完整邀请码',
                ),
                style: CashewTypography.body(color: colors.ink),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '加入后可查看本账本流水及绑定账户余额，无法查看他人未绑定的账户或存钱计划。',
              style: CashewTypography.caption(color: colors.ink3),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('join_invite_error'),
                style: CashewTypography.caption(color: colors.expense),
              ),
            ],
            const SizedBox(height: 16),
            CashewPrimaryButton(
              key: const Key('join_invite_submit'),
              label: '加入账本',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 48,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
