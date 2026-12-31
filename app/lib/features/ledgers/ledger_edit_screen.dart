import 'package:material_ui/material_ui.dart';

import '../../core/contracts/contracts.dart';
import '../../core/network/network.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import 'ledger_cover_art.dart';

/// Screens `25 新建账本` (`20:4500`) & `26 修改账本` (`20:4547`): identical
/// geometry — `CoverPreview` + `Card_LedgerForm` (封面图 / 类型 / 名称) +
/// gradient `Btn_保存`. Creation reseeds type-specific preset categories;
/// editing only updates metadata (server contract §5.1).
class LedgerFormScreen extends StatefulWidget {
  const LedgerFormScreen({super.key, required this.controller, this.ledgerId});

  /// Null → create mode (`25`); non-null → edit mode (`26`).
  final String? ledgerId;

  final CashewAppController controller;

  @override
  State<LedgerFormScreen> createState() => _LedgerFormScreenState();
}

class _LedgerFormScreenState extends State<LedgerFormScreen> {
  late final TextEditingController _nameController;
  late String _coverKey;
  String? _ledgerType;
  bool _submitting = false;
  String? _error;
  late String _initialName;
  late String _initialCoverKey;
  late String? _initialLedgerType;

  bool get _isEdit => widget.ledgerId != null;

  @override
  void initState() {
    super.initState();
    final ledger = _ledger();
    _initialName = (ledger?.name ?? '') as String;
    _initialCoverKey =
        (ledger?.coverKey ?? kCashewCoverPresets.last.key) as String;
    _initialLedgerType = ledger?.ledgerType as String?;
    _nameController = TextEditingController(text: _initialName);
    _coverKey = _initialCoverKey;
    _ledgerType = _initialLedgerType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  dynamic _ledger() {
    if (!_isEdit) return null;
    for (final ledger in widget.controller.ledgers) {
      if (ledger.id == widget.ledgerId) return ledger;
    }
    return null;
  }

  String _typeLabel(String? key) {
    if (key == null) return '';
    for (final type in kCashewLedgerTypes) {
      if (type.key == key) return '${type.label}账本';
    }
    return key;
  }

  Future<void> _pickCover() async {
    final picked = await showCashewBottomSheet<String>(
      context: context,
      builder: (sheetContext) => _CoverPickerSheet(selectedKey: _coverKey),
    );
    if (picked != null) setState(() => _coverKey = picked);
  }

  Future<void> _pickType() async {
    final picked = await showCashewBottomSheet<String>(
      context: context,
      builder: (sheetContext) =>
          _TypePickerSheet(selectedKey: _ledgerType, forCreation: !_isEdit),
    );
    if (picked != null) setState(() => _ledgerType = picked);
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入账本名称');
      return;
    }
    if (_ledgerType == null) {
      setState(() => _error = '请选择账本类型');
      return;
    }
    final ctrl = widget.controller;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        await ctrl.updateLedgerCommand(
          ledgerId: widget.ledgerId!,
          name: name,
          coverKey: _coverKey,
          ledgerType: _ledgerType,
        );
      } else {
        await ctrl.createLedgerCommand(
          name: name,
          ledgerType: _ledgerType!,
          coverKey: _coverKey,
        );
      }
      if (!mounted) return;
      Navigator.of(context).maybePop();
    } on CashewApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _saveErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = '保存失败，请稍后重试';
      });
    }
  }

  static String _saveErrorMessage(CashewApiException e) {
    switch (e.errorResponse?.errorCode) {
      case CashewErrorCode.validationFailed:
        return '名称或封面不合法，请检查输入';
      case CashewErrorCode.authForbidden:
        return '没有权限执行该操作';
      case CashewErrorCode.lockTimeout:
      case CashewErrorCode.serviceUnavailable:
        return '服务器繁忙，请稍后重试';
      default:
        return '保存失败，请稍后重试';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final title = _isEdit ? '修改账本' : '新建账本';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              CashewBackTitleRow(
                backKey: const Key('ledger_form_back_button'),
                title: title,
                onBack: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(height: 18),
              // CoverPreview `358×136, r=18` matching Figma `25`/`26` (pure cover art).
              CashewCoverArt(coverKey: _coverKey),
              const SizedBox(height: 10),
              _FormCard(
                children: [
                  _FormRow(
                    height: 72,
                    leading: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '封面图',
                          style: CashewTypography.detailRow(color: colors.ink),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '封面图会作为主页的背景图来展示',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                      ],
                    ),
                    onTap: _pickCover,
                    trailingIcon: true,
                  ),
                  _Divider(),
                  _FormRow(
                    height: 56,
                    label: '类型',
                    trailingText: _ledgerType == null
                        ? null
                        : _typeLabel(_ledgerType),
                    placeholder: '点此输入...',
                    onTap: _pickType,
                  ),
                  _Divider(),
                  _FormRow(
                    height: 56,
                    label: '名称',
                    child: TextField(
                      key: const Key('ledger_form_name_field'),
                      controller: _nameController,
                      textAlign: TextAlign.right,
                      maxLength: 20,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        counterText: '',
                        hintText: '点此输入...',
                        hintStyle: CashewTypography.body(
                          color: colors.inputPlaceholderOnWhite,
                        ),
                      ),
                      style: CashewTypography.body(color: colors.ink),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  key: const Key('ledger_form_error'),
                  style: CashewTypography.caption(color: colors.expense),
                ),
              ],
              const SizedBox(height: 8),
              CashewPrimaryButton(
                key: const Key('ledger_form_save_button'),
                label: '保存',
                fullWidth: true,
                borderRadius: 14,
                minHeight: 48,
                isLoading: _submitting,
                onPressed: _submitting ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(height: 1, color: colors.divider);
  }
}

class _FormRow extends StatelessWidget {
  const _FormRow({
    required this.height,
    this.label,
    this.leading,
    this.trailingText,
    this.placeholder,
    this.child,
    this.onTap,
    this.trailingIcon = false,
  });

  final double height;
  final String? label;
  final Widget? leading;
  final String? trailingText;
  final String? placeholder;
  final Widget? child;
  final VoidCallback? onTap;
  final bool trailingIcon;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final row = SizedBox(
      height: height,
      child: Row(
        children: [
          if (leading != null)
            Expanded(child: leading!)
          else ...[
            Text(label!, style: CashewTypography.detailRow(color: colors.ink)),
            const SizedBox(width: 16),
          ],
          if (child != null)
            Expanded(child: child!)
          else if (trailingText != null)
            Expanded(
              child: Text(
                trailingText!,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.body(color: colors.ink),
              ),
            )
          else if (placeholder != null)
            Expanded(
              child: Text(
                placeholder!,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CashewTypography.body(
                  color: colors.inputPlaceholderOnWhite,
                ),
              ),
            ),
          if (trailingIcon) ...[
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 16, color: colors.ink3),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: row,
    );
  }
}

/// Preset cover picker sheet (v1 has NO image upload — presets only).
class _CoverPickerSheet extends StatelessWidget {
  const _CoverPickerSheet({required this.selectedKey});

  final String selectedKey;

  @override
  Widget build(BuildContext context) {
    return CashewBottomSheetShell(
      title: '选择封面图',
      onClose: () => Navigator.of(context).pop(),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: kCashewCoverPresets.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final preset = kCashewCoverPresets[index];
          final selected = preset.key == selectedKey;
          return InkWell(
            key: Key('cover_option_${preset.key}'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.of(context).pop(preset.key),
            child: CashewCoverArt(
              coverKey: preset.key,
              height: 84,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    preset.name,
                    style: CashewTypography.cjk(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (selected)
                    Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: Color(0xFF0066F0),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Type picker sheet: 5 preset templates. For creation the sheet notes that
/// type-specific preset categories are initialized; editing never reseeds.
class _TypePickerSheet extends StatelessWidget {
  const _TypePickerSheet({
    required this.selectedKey,
    required this.forCreation,
  });

  final String? selectedKey;
  final bool forCreation;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '选择账本类型',
      onClose: () => Navigator.of(context).pop(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final type in kCashewLedgerTypes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: CashewSelectOptionTile(
                key: Key('ledger_type_option_${type.key}'),
                title: '${type.label}账本',
                selected: type.key == selectedKey,
                onTap: () => Navigator.of(context).pop(type.key),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            forCreation ? '新建账本将按所选类型自动初始化两级预置分类' : '修改类型仅更新账本元数据，不会重置已有分类',
            key: const Key('ledger_type_hint'),
            textAlign: TextAlign.center,
            style: CashewTypography.caption(color: colors.ink3),
          ),
        ],
      ),
    );
  }
}
